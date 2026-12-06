"""Read-only status for the release channel used by the Windows launcher."""

import re
from pathlib import Path
from urllib.parse import urlsplit

from PySide6.QtCore import QDateTime, QObject, Property, QProcess, QProcessEnvironment, QTimer, Signal, Slot

VERSION = "v2.4"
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

    @Slot()
    def check(self):
        if self._busy or self._closed or self._process.state() != QProcess.ProcessState.NotRunning:
            return
        self._latest = "—"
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
        self._timeout.start()
        self._process.start("git", args)

    def _finished(self, code, _exit_status):
        if not self._busy:
            return
        output = bytes(self._process.readAllStandardOutput()).decode("utf-8", errors="replace")
        if code != 0:
            self._complete("Không kiểm tra được nguồn cập nhật")
        elif self._step == "local":
            self._installed = output.strip()
            self._run("remote", ["ls-remote", self._remote, RELEASE_BRANCH, RELEASE_TAG_PREFIX + "*"])
        else:
            commit, latest = release_details(output)
            if not commit:
                self._complete("Nguồn cập nhật chưa có nhánh mochi-release")
            elif commit == self._installed:
                self._latest = latest if latest.startswith("v") else VERSION
                self._complete("Đang dùng bản mới nhất")
            else:
                self._latest = latest
                self._complete("Có mã bản phát hành khác. Mở lại Mochi để trình chạy kiểm tra.")

    def _failed(self, error):
        if self._busy and error == QProcess.ProcessError.FailedToStart:
            self._complete("Không khởi chạy được Git")

    def _timed_out(self):
        self._complete("Kiểm tra quá thời gian. Hãy thử lại.")
        self._process.kill()

    def _complete(self, message):
        self._timeout.stop()
        self._busy = False
        self._status = message
        self._checked_at = QDateTime.currentDateTime().toString("dd/MM/yyyy HH:mm:ss")
        self.changed.emit()

    def close(self):
        self._closed = True
        self._busy = False
        self._timeout.stop()
        if self._process.state() != QProcess.ProcessState.NotRunning:
            self._process.kill()
            self._process.waitForFinished(500)
