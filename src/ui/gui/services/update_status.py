"""Check and stage Mochi releases from the configured Git channel."""

import os
import re
import sys
from pathlib import Path
from urllib.parse import urlsplit

from PySide6.QtCore import QDateTime, QObject, Property, QProcess, QProcessEnvironment, QTimer, Signal, Slot

VERSION = "v2.7.1"
RELEASE_BRANCH = "refs/heads/mochi-release"
RELEASE_TAG_PREFIX = "refs/tags/mochi-v"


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

    @Property(str, constant=True)
    def result(self):
        return self._result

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

    def _begin(self, *, apply):
        if self._busy or self._closed or self._process.state() != QProcess.ProcessState.NotRunning:
            return
        self._latest = "—"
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
                "fetch": "Không tải được bản cập nhật. Mochi vẫn đang chạy bản hiện tại.",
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
            self._status = "Đã tải xong. Đang chuẩn bị mở lại Mochi…"
            self.changed.emit()
            if not self._reveal.isActive():
                self._restart_if_ready()
        else:
            commit, latest = release_details(output)
            if not commit:
                self._complete("Nguồn cập nhật chưa có nhánh mochi-release")
            elif commit == self._installed:
                self._latest = latest if latest.startswith("v") else VERSION
                self._complete("Đang dùng bản mới nhất")
            else:
                self._latest = latest
                if self._apply_when_found:
                    self._target = commit
                    if self._conversation_active:
                        self._stage = "waiting"
                        self._status = "Có bản mới. Mochi sẽ cập nhật sau lượt trò chuyện."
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
            self._complete("Không mở được trình cập nhật. Mochi vẫn chạy bản hiện tại.")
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
        self._status = message
        self._checked_at = QDateTime.currentDateTime().toString("dd/MM/yyyy HH:mm:ss")
        self.changed.emit()

    def close(self):
        self._closed = True
        self._reveal.stop()
        self._busy = False
        self._timeout.stop()
        if self._process.state() != QProcess.ProcessState.NotRunning:
            self._process.kill()
            self._process.waitForFinished(500)
