"""Optional native YouTube audio playback with an isolated resolver process."""

import importlib.util
import json
from pathlib import Path
import sys
from urllib.parse import urlsplit

from PySide6.QtCore import QObject, Property, QProcess, QTimer, QUrl, Signal, Slot
from PySide6.QtMultimedia import QAudioOutput, QMediaPlayer


class YouTubeAudio(QObject):
    changed = Signal()

    def __init__(self, parent=None):
        super().__init__(parent)
        self._message = ""
        self._title = ""
        self._url = ""
        self._job = ""
        self._autoplay = False
        self._process = QProcess(self)
        self._process.finished.connect(self._finished)
        self._process.errorOccurred.connect(self._process_error)
        self._timer = QTimer(self, singleShot=True)
        self._timer.timeout.connect(self._timeout)
        self._output = QAudioOutput(self)
        self._player = QMediaPlayer(self)
        self._player.setAudioOutput(self._output)
        self._player.mediaStatusChanged.connect(self._media_status)
        self._player.errorOccurred.connect(self._playback_error)

    @Property(bool, notify=changed)
    def installed(self):
        return importlib.util.find_spec("pytubefix") is not None

    @Property(bool, notify=changed)
    def busy(self):
        return bool(self._job)

    @Property(bool, notify=changed)
    def pending(self):
        return bool(self._url and not self._title)

    @Property(str, notify=changed)
    def message(self):
        return self._message

    @Property(str, notify=changed)
    def title(self):
        return self._title

    def _notify(self, text):
        self._message = text
        self.changed.emit()

    def _start(self, job, executable, args, timeout):
        self._job = job
        self._timer.start(timeout)
        self._process.start(executable, args)
        self.changed.emit()

    @Slot()
    def install(self):
        if self.busy or self.installed or self._process.state() != QProcess.ProcessState.NotRunning:
            return
        self._notify("Đang cài bộ phát thử nghiệm…")
        self._start("install", "uv", ["pip", "install", "--python", sys.executable,
                                    "pytubefix==11.4.0"], 120000)

    def search(self, query, autoplay):
        if self.busy or self._process.state() != QProcess.ProcessState.NotRunning:
            return
        if not self.installed:
            self._notify("Mở ⋯ → YouTube và bấm Cài bộ phát để dùng chế độ này.")
            return
        self.stop()
        self._autoplay = autoplay
        self._notify("Đang tìm: " + query)
        worker = Path(__file__).with_name("youtube_audio_worker.py")
        self._start("search", sys.executable, [str(worker), query], 35000)

    def _finished(self, code, _status):
        job, self._job = self._job, ""
        self._timer.stop()
        data = bytes(self._process.readAllStandardOutput())
        self._process.readAllStandardError()
        if not job:
            return
        if job == "install":
            importlib.invalidate_caches()
            self._notify("Đã cài bộ phát. Hãy thử lại câu lệnh." if code == 0 and self.installed
                         else "Cài bộ phát thất bại.")
            return
        if code:
            self._notify("YouTube chưa cung cấp được luồng âm thanh cho bài này.")
            return
        try:
            result = json.loads(data)
            title, url = result["title"], result["url"]
            parsed = urlsplit(url)
            host = parsed.hostname or ""
            if parsed.scheme != "https" or not host.endswith(".googlevideo.com") or not title.strip():
                raise ValueError
        except (ValueError, TypeError, KeyError, AttributeError):
            self._notify("Chưa tìm được bài khớp có luồng âm thanh phát được.")
            return
        self._url = url
        self._candidate = title.strip()[:240]
        if self._autoplay:
            self.confirm()
        else:
            self._notify(f"Đã tìm thấy: {self._candidate}. Nói “phát đi” hoặc bấm Phát.")

    def request_confirmation(self):
        if self.pending:
            self.confirm()
        elif self._job == "search":
            self._autoplay = True
            self._notify("Đang tìm bài. Đào sẽ phát khi có kết quả.")
        elif not self._title:
            self._notify("Hãy tìm bài hát rồi nói “phát đi”.")

    @Slot()
    def confirm(self):
        if not self.pending:
            return
        url, self._url = self._url, ""
        self._title = self._candidate
        self._notify("Đang mở âm thanh…")
        self._player.setSource(QUrl(url))
        self._player.play()

    @Slot()
    def stop(self):
        if self._job == "search":
            self._job = ""
            self._timer.stop()
            self._process.kill()
        self._title = self._url = ""
        self._player.stop()
        self._player.setSource(QUrl())
        self._notify("")

    def close(self):
        self._job = ""
        self._timer.stop()
        if self._process.state() != QProcess.ProcessState.NotRunning:
            self._process.kill()
            self._process.waitForFinished(1000)
        self.stop()

    def _timeout(self):
        self._job = ""
        self._process.kill()
        self._notify("Quá thời gian xử lý. Hãy thử lại.")

    def _process_error(self, error):
        if self._job and error == QProcess.ProcessError.FailedToStart:
            self._job = ""
            self._timer.stop()
            self._notify("Không chạy được bộ phát. Kiểm tra Python và uv.")

    def _media_status(self, status):
        if self._title and status == QMediaPlayer.MediaStatus.EndOfMedia:
            self.stop()

    def _playback_error(self, _error, _details):
        if not self._title:
            return
        self.stop()
        self._notify("Không phát được luồng này. Thử bài khác hoặc mở YouTube.")
