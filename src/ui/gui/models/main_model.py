"""主窗口 ViewModel."""

from pathlib import Path

from PySide6.QtCore import QObject, Property, QTimer, Qt, Signal, Slot

from src.audio_codecs.mochi_meter import playback_level

from src.i18n import off_locale_changed, on_locale_changed, t
from src.ui.gui.models.base_model import BaseModel
from src.ui.gui.services.update_status import UpdateStatus


class MainModel(BaseModel):
    """主窗口数据模型."""

    # 信号
    faceChanged = Signal()
    mouthChanged = Signal()
    ttsTextChanged = Signal()
    mediaLineChanged = Signal()
    serverTrackChanged = Signal()
    emotionUrlChanged = Signal()
    statusTextChanged = Signal()
    connectedChanged = Signal()
    autoModeChanged = Signal()
    modeTextChanged = Signal()
    buttonTextChanged = Signal()
    _localeChangeRequested = Signal(str)

    def __init__(self, parent=None):
        super().__init__(parent)
        self._closed = False
        self._updates = UpdateStatus(Path(__file__).resolve().parents[4], self)
        self._phase = "idle"
        self._emotion = "neutral"
        self._mouth = 0.0
        self._meter = QTimer(self)
        self._meter.setInterval(33)
        self._meter.timeout.connect(self._sample_mouth)
        self._waiting = QTimer(self)
        self._waiting.setSingleShot(True)
        self._waiting.timeout.connect(lambda: self.set_face_phase("idle"))
        self._tts_text = ""
        self._media_line = ""
        self._server_track = ""
        self._emotion_url = ""
        self._status_text = ""
        self._connected = False
        self._auto_mode = False
        self._mode_text = t("main.mode.manual")
        self._button_text = t("main.button.hold_to_talk")
        self._has_custom_button_text = False
        self._localeChangeRequested.connect(
            self._on_locale_changed_ui, Qt.ConnectionType.QueuedConnection
        )
        on_locale_changed(self._on_locale_changed)

    def _on_locale_changed(self, locale_code: str) -> None:
        if self._closed:
            return
        try:
            self._localeChangeRequested.emit(locale_code)
        except RuntimeError:
            pass

    @Slot(str)
    def _on_locale_changed_ui(self, _locale_code: str) -> None:
        if self._closed:
            return
        new_mode = t("main.mode.auto" if self._auto_mode else "main.mode.manual")
        if self._mode_text != new_mode:
            self._mode_text = new_mode
            self.modeTextChanged.emit()
        if not self._has_custom_button_text:
            new_btn = t(
                "main.button.start_chat"
                if self._auto_mode
                else "main.button.hold_to_talk"
            )
            if self._button_text != new_btn:
                self._button_text = new_btn
                self.buttonTextChanged.emit()

    def close(self) -> None:
        if not self._closed:
            self._closed = True
            self._updates.close()
            self._meter.stop()
            self._waiting.stop()
            off_locale_changed(self._on_locale_changed)

    @Property(QObject, constant=True)
    def updates(self):
        return self._updates

    @Property(str, notify=serverTrackChanged)
    def serverTrack(self) -> str:
        return self._server_track

    def set_server_track(self, title: str) -> None:
        if self._server_track != title:
            self._server_track = title
            self.serverTrackChanged.emit()

    @Property(str, notify=faceChanged)
    def facePhase(self) -> str:
        return self._phase

    @Property(str, notify=faceChanged)
    def faceEmotion(self) -> str:
        return self._emotion

    @Property(float, notify=mouthChanged)
    def mouthLevel(self) -> float:
        return self._mouth

    def _sample_mouth(self) -> None:
        target = playback_level() if self._phase == "speaking" else 0.0
        response = 0.63 if target > self._mouth else 0.30
        level = self._mouth + (target - self._mouth) * response
        level = level if level > 0.012 else 0.0
        if level != self._mouth:
            self._mouth = level
            self.mouthChanged.emit()

    def set_face_phase(self, phase: str) -> None:
        self._updates.setConversationActive(phase in ("listening", "thinking", "speaking"))
        self._waiting.stop()
        if phase == "thinking":
            self._waiting.start(20000)
        self._phase = phase
        if phase == "speaking":
            self._meter.start()
        else:
            self._meter.stop()
            self._mouth = 0.0
            self.mouthChanged.emit()
        self.faceChanged.emit()

    def set_face_emotion(self, emotion: str) -> None:
        self._emotion = emotion
        self.faceChanged.emit()

    @Slot()
    def finish_recording(self) -> None:
        if self._phase == "listening":
            self.set_face_phase("thinking")

    # ========== Properties ==========

    @Property(str, notify=ttsTextChanged)
    def ttsText(self) -> str:
        # 历史属性名还是 ttsText，实际是对话内容
        return self._tts_text

    @Property(str, notify=mediaLineChanged)
    def mediaLine(self) -> str:
        return self._media_line

    @Property(str, notify=emotionUrlChanged)
    def emotionUrl(self) -> str:
        return self._emotion_url

    @Property(str, notify=statusTextChanged)
    def statusText(self) -> str:
        return self._status_text

    @Property(bool, notify=connectedChanged)
    def connected(self) -> bool:
        return self._connected

    @Property(bool, notify=autoModeChanged)
    def autoMode(self) -> bool:
        return self._auto_mode

    @Property(str, notify=modeTextChanged)
    def modeText(self) -> str:
        return self._mode_text

    @Property(str, notify=buttonTextChanged)
    def buttonText(self) -> str:
        return self._button_text

    # ========== Setters ==========

    def set_chat_text(self, text: str):
        if self._tts_text != text:
            self._tts_text = text
            self.ttsTextChanged.emit()

    def set_media_line(self, text: str):
        if self._media_line != text:
            self._media_line = text
            self.mediaLineChanged.emit()

    def set_emotion_url(self, url: str):
        if self._emotion_url != url:
            self._emotion_url = url
            self.emotionUrlChanged.emit()

    def set_status(self, status: str, connected: bool):
        status_changed = self._status_text != status
        connected_changed = self._connected != connected

        if status_changed:
            self._status_text = status
            self.statusTextChanged.emit()

        if connected_changed:
            self._connected = connected
            self.connectedChanged.emit()

    def set_auto_mode(self, auto: bool):
        # 默认按钮文案；对话进行中会再被 Session 改成「停止对话」
        if self._auto_mode != auto:
            self._auto_mode = auto
            self._has_custom_button_text = False
            self._mode_text = t("main.mode.auto" if auto else "main.mode.manual")
            self._button_text = t(
                "main.button.start_chat" if auto else "main.button.hold_to_talk"
            )
            self.autoModeChanged.emit()
            self.modeTextChanged.emit()
            self.buttonTextChanged.emit()

    def set_button_text(self, text: str):
        self._has_custom_button_text = True
        if self._button_text != text:
            self._button_text = text
            self.buttonTextChanged.emit()
