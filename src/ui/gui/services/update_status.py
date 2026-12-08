"""Check and stage Mochi releases from the configured Git channel."""

from dataclasses import dataclass
import os
import re
import sys
import unicodedata
from pathlib import Path
from urllib.parse import urlsplit

from PySide6.QtCore import QDateTime, QObject, Property, QProcess, QProcessEnvironment, QTimer, Signal, Slot

VERSION = "v2.8.7"
RELEASE_BRANCH = "refs/heads/mochi-release"
RELEASE_TAG_PREFIX = "refs/tags/mochi-v"
_UPDATE_PROMPT = "Đào có bản cập nhật mới. Bạn muốn cập nhật bây giờ hay để sau?"
_ACCEPT_REPLIES = {
    "đồng ý", "đồng ý cập nhật", "cập nhật", "cập nhật đi", "cập nhật ngay",
    "làm đi", "ok", "okay", "ô kê", "ok cập nhật", "ok làm đi", "đồng ý làm đi",
    "tôi đồng ý", "tôi đồng ý cập nhật", "cập nhật cho tôi",
}
_LATER_REPLIES = {"để sau", "để sau nhé", "để sau nha", "ok để sau", "chưa cập nhật"}


@dataclass(frozen=True)
class UpdateOffer:
    remote: str
    installed: str
    target: str


def _reply_text(text: str) -> str:
    text = unicodedata.normalize("NFC", text).casefold()
    words = " ".join(re.findall(r"[^\W_]+", text))
    return words.removeprefix("đào ơi ")


def release_details(output: str) -> tuple[str, str]:
    refs = {fields[1]: fields[0] for line in output.splitlines()
            if len(fields := line.split()) == 2}
    commit = refs.get(RELEASE_BRANCH, "")
    if not re.fullmatch(r"[0-9a-f]{40,64}", commit):
        return "", ""
    versions = []
    for ref, target in refs.items():
        tag = ref.removesuffix("^{}")
        version = tag.removeprefix(RELEASE_TAG_PREFIX)
        if tag.startswith(RELEASE_TAG_PREFIX) and re.fullmatch(r"\d+(\.\d+){1,2}", version):
            if refs.get(tag + "^{}", target) == commit:
                versions.append(version)
    if versions:
        latest = max(versions, key=lambda version: tuple(map(int, version.split("."))))
        return commit, "v" + latest
    return commit, commit[:8]


class UpdateStatus(QObject):
    changed = Signal()
    restartRequested = Signal()

    def __init__(self, client: Path, parent=None):
        super().__init__(parent)
        self._client = client
        self._status = "Chưa kiểm tra"
        self._latest = "—"
        self._checked_at = "—"
        self._busy = False
        self._remote = ""
        self._installed = ""
        self._closed = False
        self._step = ""
        self._target = ""
        self._stage = ""
        self._apply_when_found = False
        self._conversation_active = False
        self._offer: UpdateOffer | None = None
        self._prompted: set[UpdateOffer] = set()
        self._awaiting_reply = False
        self._voice_reply_armed = False
        self._voice_approval: UpdateOffer | None = None
        self._required_offer: UpdateOffer | None = None
        self._check_timer = QTimer(self, singleShot=True)
        self._check_timer.timeout.connect(self._check_in_background)
        self._reply_timer = QTimer(self, singleShot=True, interval=90000)
        self._reply_timer.timeout.connect(self._end_prompt)
        self._result = os.environ.pop("MOCHI_UPDATE_RESULT", "")
        self._reveal = QTimer(self)
        self._reveal.setSingleShot(True)
        self._reveal.setInterval(2100)
        self._reveal.timeout.connect(self._restart_if_ready)
        self._process = QProcess(self)
        self._process.setWorkingDirectory(str(client))
        env = QProcessEnvironment.systemEnvironment()
        env.insert("GIT_TERMINAL_PROMPT", "0")
        env.insert("GCM_INTERACTIVE", "never")
        self._process.setProcessEnvironment(env)
        self._process.finished.connect(self._finished)
        self._process.errorOccurred.connect(self._failed)
        self._timeout = QTimer(self)
        self._timeout.setSingleShot(True)
        self._timeout.setInterval(12000)
        self._timeout.timeout.connect(self._timed_out)

    @Property(str, constant=True)
    def version(self):
        return VERSION

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Property(str, notify=changed)
    def latest(self):
        return self._latest

    @Property(str, notify=changed)
    def checkedAt(self):
        return self._checked_at

    @Property(bool, notify=changed)
    def busy(self):
        return self._busy

    @Property(str, notify=changed)
    def stage(self):
        return self._stage

    @Property(bool, notify=changed)
    def hasUpdate(self):
        return self._offer is not None

    @Property(bool, notify=changed)
    def awaitingReply(self):
        return self._awaiting_reply

    @Property(str, constant=True)
    def result(self):
        return self._result

    def start_background_checks(self):
        self._check_timer.start(3500)

    def _check_in_background(self):
        if not self._closed:
            self._check_timer.start(45 * 60 * 1000)
            self.check()

    def prompt_if_available(self) -> str:
        if self._closed or self._busy or self._offer is None or self._offer in self._prompted:
            return ""
        self._prompted.add(self._offer)
        self._awaiting_reply = True
        self._reply_timer.start()
        self.changed.emit()
        return _UPDATE_PROMPT

    def arm_voice_reply(self) -> bool:
        if not self._awaiting_reply:
            return False
        self._voice_reply_armed = True
        return True

    def _end_prompt(self):
        self._reply_timer.stop()
        self._voice_reply_armed = False
        if self._awaiting_reply:
            self._awaiting_reply = False
            self.changed.emit()

    def take_voice_reply(self, text: str) -> bool:
        if not self._voice_reply_armed or self._offer is None or not isinstance(text, str):
            return False
        reply = _reply_text(text)
        if not reply:
            return False
        self._end_prompt()
        if reply in _ACCEPT_REPLIES:
            self._voice_approval = self._offer
            return True
        if reply in _LATER_REPLIES:
            self._status = "Đã để sau. Bạn có thể cập nhật từ biểu tượng tải xuống."
            self.changed.emit()
            return True
        return False

    def finish_voice_reply(self):
        approval, self._voice_approval = self._voice_approval, None
        if approval is not None:
            self._begin(apply=True, required_offer=approval)

    def _set_offer(self, offer):
        if self._offer != offer:
            self._offer = offer
            self._end_prompt()

    @Slot(bool)
    def setConversationActive(self, active):
        self._conversation_active = active
        if not active and self._stage == "waiting":
            self._download()

    @Slot()
    def updateNow(self):
        self._begin(apply=True)

    @Slot()
    def check(self):
        self._begin(apply=False)

    def _begin(self, *, apply, required_offer=None):
        if self._busy or self._closed or self._process.state() != QProcess.ProcessState.NotRunning:
            return
        if apply:
            self._end_prompt()
        self._required_offer = required_offer
        self._apply_when_found = apply
        try:
            remote = (self._client.parent / "Mochi-Update-URL.txt").read_text(
                encoding="utf-8-sig"
            ).strip()
            if not remote:
                self._complete("Chưa cấu hình nguồn cập nhật online")
                return
            url = urlsplit(remote)
            if url.scheme != "https" or not url.hostname or url.username:
                self._complete("URL cập nhật phải là địa chỉ HTTPS hợp lệ")
                return
        except FileNotFoundError:
            self._complete("Chưa cấu hình nguồn cập nhật online")
            return
        except (OSError, ValueError):
            self._complete("Không đọc được cấu hình cập nhật")
            return
        self._remote = remote
        self._busy = True
        self._status = "Đang kiểm tra…"
        self.changed.emit()
        self._run("local", ["rev-parse", "HEAD"])

    def _run(self, step, args):
        self._step = step
        self._timeout.start(45000 if step == "fetch" else 12000)
        self._process.start("git", args)

    def _finished(self, code, _exit_status):
        if not self._busy:
            return
        output = bytes(self._process.readAllStandardOutput()).decode("utf-8", errors="replace")
        if code != 0:
            message = {
                "fetch": "Không tải được bản cập nhật. Đào vẫn đang chạy bản hiện tại.",
                "verify": "Bản phát hành không nối tiếp bản đang chạy.",
            }.get(self._step, "Không kiểm tra được nguồn cập nhật")
            self._complete(message)
        elif self._step == "local":
            self._installed = output.strip()
            self._run("remote", ["ls-remote", self._remote, RELEASE_BRANCH, RELEASE_TAG_PREFIX + "*"])
        elif self._step == "fetch":
            self._run("verify", ["merge-base", "--is-ancestor", self._installed, self._target])
        elif self._step == "verify":
            self._stage = "ready"
            self._status = "Đã tải xong. Đang chuẩn bị mở lại Đào…"
            self.changed.emit()
            if not self._reveal.isActive():
                self._restart_if_ready()
        else:
            commit, latest = release_details(output)
            if not commit:
                self._set_offer(None)
                self._complete("Nguồn cập nhật chưa có nhánh mochi-release")
            elif commit == self._installed:
                self._set_offer(None)
                self._latest = latest if latest.startswith("v") else VERSION
                self._complete("Đang dùng bản mới nhất")
            else:
                self._latest = latest
                offer = UpdateOffer(self._remote, self._installed, commit)
                self._set_offer(offer)
                if self._required_offer is not None and offer != self._required_offer:
                    self._complete("Bản cập nhật đã thay đổi. Đào sẽ hỏi lại trước khi tải.")
                elif self._apply_when_found:
                    self._target = commit
                    if self._conversation_active:
                        self._stage = "waiting"
                        self._status = "Có bản mới. Đào sẽ cập nhật sau lượt trò chuyện."
                        self.changed.emit()
                    else:
                        self._download()
                else:
                    self._complete("Có mã bản phát hành khác. Bấm Cập nhật ngay để tải.")

    def _download(self):
        self._stage = "download"
        self._status = "Đang tải dữ liệu cập nhật…"
        self.changed.emit()
        self._reveal.start()
        self._run("fetch", ["fetch", "--no-tags", self._remote, self._target])

    def _restart_if_ready(self):
        if self._stage != "ready":
            return
        helper = Path(__file__).with_name("update_restart.py")
        ok, _pid = QProcess.startDetached(
            sys.executable,
            [str(helper), str(self._client), str(os.getpid()), self._installed,
             self._target, *sys.argv[1:]],
            str(self._client),
        )
        if not ok:
            self._complete("Không mở được trình cập nhật. Đào vẫn chạy bản hiện tại.")
            return
        self._stage = "restart"
        self.changed.emit()
        self.restartRequested.emit()

    def _failed(self, error):
        if self._busy and error == QProcess.ProcessError.FailedToStart:
            self._complete("Không khởi chạy được Git")

    def _timed_out(self):
        self._complete("Kiểm tra quá thời gian. Hãy thử lại.")
        self._process.kill()

    def _complete(self, message):
        self._timeout.stop()
        self._reveal.stop()
        self._stage = ""
        self._busy = False
        self._required_offer = None
        self._status = message
        self._checked_at = QDateTime.currentDateTime().toString("dd/MM/yyyy HH:mm:ss")
        self.changed.emit()

    def close(self):
        self._closed = True
        self._check_timer.stop()
        self._end_prompt()
        self._voice_approval = None
        self._reveal.stop()
        self._busy = False
        self._timeout.stop()
        if self._process.state() != QProcess.ProcessState.NotRunning:
            self._process.kill()
            self._process.waitForFinished(500)
