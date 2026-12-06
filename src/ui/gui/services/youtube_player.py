"""Resolve a song using YouTube Data API and keep explicit playback state."""

import html
import json
import re
import unicodedata
from urllib.parse import urlencode

from PySide6.QtCore import QObject, Property, QUrl, Signal, Slot
from PySide6.QtNetwork import QNetworkAccessManager, QNetworkReply, QNetworkRequest

VIDEO_ID = re.compile(r"[A-Za-z0-9_-]{11}")


def _words(text):
    value = text.casefold().replace("đ", "d")
    value = "".join(letter for letter in unicodedata.normalize("NFD", value)
                    if not unicodedata.combining(letter))
    return set(re.findall(r"[a-z0-9]+", value))


def resolve_song(items, title, artist):
    title_words, artist_words = _words(title), _words(artist)
    if not title_words or not isinstance(items, list):
        return None
    for result in items:
        if not isinstance(result, dict):
            continue
        snippet, identity = result.get("snippet"), result.get("id")
        if not isinstance(snippet, dict) or not isinstance(identity, dict):
            continue
        video_id = identity.get("videoId", "")
        name = html.unescape(str(snippet.get("title", "")))
        channel = html.unescape(str(snippet.get("channelTitle", "")))
        if (isinstance(video_id, str) and VIDEO_ID.fullmatch(video_id)
                and title_words <= _words(name)
                and artist_words <= _words(name + " " + channel)):
            return video_id, name, channel
    return None


class YouTubePlayer(QObject):
    changed = Signal()

    def __init__(self, settings, parent=None):
        super().__init__(parent)
        self._settings = settings
        self._network = QNetworkAccessManager(self)
        self._reply = None
        self._candidate = None
        self._video_id = ""
        self._status = "Nhập tên bài hát hoặc ca sĩ để tìm."
        self._busy = False

    @Property(bool, notify=changed)
    def configured(self):
        return bool(self._key())

    def _key(self):
        return self._settings.value("youtube/dataApiKey", "", type=str).strip()

    @Slot(str)
    def saveKey(self, key):
        self._settings.setValue("youtube/dataApiKey", key.strip())
        self._status = ("Đã lưu khóa YouTube." if self.configured
                        else "Đã xóa khóa YouTube.")
        self.changed.emit()

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Property(bool, notify=changed)
    def busy(self):
        return self._busy

    @Property(bool, notify=changed)
    def pending(self):
        return self._candidate is not None and not self._video_id

    @Property(str, notify=changed)
    def videoId(self):
        return self._video_id

    @Slot()
    def reset(self):
        reply, self._reply = self._reply, None
        if reply:
            reply.abort()
        self._candidate = None
        self._video_id = ""
        self._busy = False
        self._status = "Nhập tên bài hát hoặc ca sĩ để tìm."
        self.changed.emit()

    @Slot()
    def confirm(self):
        if self.pending:
            self._play()

    def _play(self):
        self._video_id, title, _channel = self._candidate
        self._status = "Đang mở bài: " + title
        self.changed.emit()

    @Slot(str, bool)
    def search(self, query, play):
        query = " ".join(query.split())[:240]
        if not query:
            return
        self.reset()
        key = self._key()
        if not key:
            self._status = "Nhập khóa YouTube Data API để tìm và phát trong Đào."
            self.changed.emit()
            return

        # Keep the requested artist separate so automatic playback can reject
        # results for a different performer.
        terms = re.split(r"\s+của\s+", query, maxsplit=1, flags=re.IGNORECASE)
        title = terms[0]
        artist = terms[1] if len(terms) > 1 else ""
        params = urlencode({
            "part": "snippet", "type": "video", "videoEmbeddable": "true",
            "maxResults": 10, "q": " ".join(terms), "relevanceLanguage": "vi",
        })
        request = QNetworkRequest(QUrl("https://www.googleapis.com/youtube/v3/search?" + params))
        request.setRawHeader(b"x-goog-api-key", key.encode("utf-8"))
        request.setTransferTimeout(12000)
        reply = self._network.get(request)
        self._reply = reply
        self._busy = True
        self._status = "Đang tìm: " + query
        self.changed.emit()

        def on_finished():
            reply.deleteLater()
            if self._reply is not reply:
                return
            self._reply = None
            self._busy = False
            if reply.error() != QNetworkReply.NetworkError.NoError:
                self._status = "YouTube chưa trả kết quả. Kiểm tra kết nối, khóa API và hạn mức."
                self.changed.emit()
                return
            try:
                items = json.loads(bytes(reply.readAll())).get("items", [])
            except (ValueError, AttributeError):
                items = []
            self._candidate = resolve_song(items, title, artist)
            if self._candidate is None:
                self._status = "Chưa tìm được video khớp. Bạn có thể nói lại tên bài và ca sĩ."
                self.changed.emit()
            elif play:
                self._play()
            else:
                _, name, channel = self._candidate
                self._status = f"Đã tìm thấy: {name} · {channel}. Nói “phát đi” hoặc bấm Phát."
                self.changed.emit()

        reply.finished.connect(on_finished)
