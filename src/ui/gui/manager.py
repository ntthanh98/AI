"""GUI ViewManager：组合 QmlAppHost / 主界面 / 设置控制器，实现 ViewPort."""

import sys
from time import monotonic
from urllib.parse import urlsplit
from collections.abc import Callable

from PySide6.QtCore import QObject, QPoint, Property, QSettings, QUrl, Signal, Slot
from PySide6.QtGui import QDesktopServices
from PySide6.QtWidgets import QApplication

from src.core.event_bus import EventBus, Events
from src.core.task_manager import TaskManager
from src.logging import get_logger
from src.ui.gui.i18n_bridge import I18nBridge
from src.ui.gui.models import MainModel
from src.ui.gui.qml_host import QmlAppHost
from src.ui.gui.services import EmotionService, TrayService
from src.ui.gui.services.reminders import Reminders
from src.ui.gui.services.windows_notifications import WindowsNotifications
from src.ui.gui.services.server_music import server_track_message
from src.ui.gui.services.youtube_audio import YouTubeAudio
from src.ui.gui.services.youtube_player import YouTubePlayer
from src.ui.gui.services.youtube_search import music_command, search_url
from src.ui.gui.settings_controller import SettingsController
from src.ui.shared.bridge import EventBridge
from src.utils.config_manager import ConfigManager, get_config

logger = get_logger()


class GuiViewManager(QObject):
    """GUI 界面入口（ViewPort + 设置辅助）.

    设备激活在容器启动前由 GuiActivation 独立窗口完成，主界面不再挂激活 Model/API。
    """

    showYouTube = Signal()

    def __init__(
        self,
        event_bus: EventBus,
        task_manager: TaskManager | None = None,
        config_manager: ConfigManager | None = None,
        runtime_tool_names: Callable[[], tuple[str, ...]] | None = None,
    ):
        super().__init__()
        self._event_bus = event_bus
        self._network_config = config_manager
        self._mochi_settings = QSettings("Mochi", "Mochi Windows")
        self._reminders = Reminders(self._mochi_settings, self)
        self._reminders.due.connect(self._notify_reminder)
        self._youtube = YouTubePlayer(self._mochi_settings, self)
        self._youtube_audio = YouTubeAudio(self)
        self._running = False
        self._last_voice_search: tuple[str, float] | None = None

        self._owns_tasks = task_manager is None
        if task_manager is not None:
            self._tasks = task_manager
        else:
            self._tasks = TaskManager()
            self._tasks.initialize()

        self._bridge = EventBridge(event_bus, task_manager=self._tasks)
        self._i18n_bridge = I18nBridge()
        self._host = QmlAppHost()
        self._main_model = MainModel()
        self._windows_notifications = WindowsNotifications(
            self._mochi_settings, self._tasks, self._can_read_windows_notification, self
        )
        self._main_model.updates.changed.connect(self._announce_pending_update)
        self._main_model.faceChanged.connect(self._announce_pending_update)
        self._main_model.serverTrackChanged.connect(self._announce_pending_update)
        self._youtube.changed.connect(self._announce_pending_update)
        self._youtube_audio.changed.connect(self._announce_pending_update)
        self._emotion_service = EmotionService()
        self._settings = SettingsController(
            event_bus,
            self._tasks,
            self._bridge,
            config_manager=config_manager,
            runtime_tool_names=runtime_tool_names,
        )
        self._tray_service: TrayService | None = None

        self._event_bus.on(Events.UI_TOGGLE_WINDOW, self._on_toggle_window)
        logger.debug("GuiViewManager: 已订阅窗口切换事件")

    async def start(self, mode: str = "gui"):
        logger.info("GuiViewManager: 启动 GUI...")
        self._running = True

        self._host.create_engine()
        self._host.inject_context(
            {
                "eventBridge": self._bridge,
                "mochiDesktop": self,
                "mainModel": self._main_model,
                "settingsModel": self._settings.ensure_model(),
                "emotionService": self._emotion_service,
                "i18n": self._i18n_bridge,
            }
        )
        self._host.load_main()
        # Windows 上主动显示主窗口，避免它留在启动器后面。
        self._host.show_root(activate=sys.platform == "win32")
        self._setup_tray()
        self._reminders.start()
        self._windows_notifications.start()
        self._main_model.updates.start_background_checks()
        self.set_emotion("neutral")
        logger.info("GuiViewManager: GUI 启动完成")

    async def close(self):
        logger.info("GuiViewManager: 正在关闭...")
        self._running = False
        self._reminders.close()
        await self._windows_notifications.close()
        self._youtube.reset()
        self._youtube_audio.close()
        self._event_bus.off(Events.UI_TOGGLE_WINDOW, self._on_toggle_window)
        if self._tray_service:
            self._tray_service.hide()
        try:
            self._host.shutdown()
        finally:
            self._i18n_bridge.close()
            self._main_model.close()
            self._settings.close()
            if self._owns_tasks:
                await self._tasks.cancel_all()
        logger.info("GuiViewManager: 已关闭")

    def _setup_tray(self) -> None:
        root = self._host.root_window()
        if root is None:
            return
        self._tray_service = TrayService(root)
        self._tray_service.setup(
            on_show=self._host.show_root,
            on_quit=self._request_quit,
        )

    @Property(QObject, constant=True)
    def windowsNotifications(self):
        return self._windows_notifications

    def _can_read_windows_notification(self) -> bool:
        return (
            self._main_model.facePhase in ("idle", "offline")
            and not (self._youtube_audio.title or self._youtube.videoId or self._main_model.serverTrack)
        )

    def _announce_pending_update(self):
        if not self._running or self._main_model.facePhase != "idle":
            return
        if self._can_read_windows_notification():
            message = self._main_model.updates.prompt_if_available()
            if message:
                self._windows_notifications.announce(message)

    @Slot()
    def beginUpdateReply(self):
        if self._main_model.facePhase == "idle" and self._main_model.updates.arm_voice_reply():
            self._windows_notifications.stop_announcement()

    def take_update_reply(self, text):
        return self._main_model.updates.take_voice_reply(text)

    def finish_update_reply(self):
        self._main_model.updates.finish_voice_reply()

    @Property(QObject, constant=True)
    def reminders(self):
        return self._reminders

    @Slot(str, str)
    def _notify_reminder(self, title: str, body: str) -> None:
        QApplication.beep()
        if self._tray_service:
            self._tray_service.notify(title, body)

    def _request_quit(self) -> None:
        self._tasks.spawn(
            self._event_bus.emit(Events.UI_QUIT_REQUEST), name="ui:quit_request"
        )

    async def _on_toggle_window(self, data=None):
        logger.debug("GuiViewManager: 收到窗口切换事件")
        self.toggle_window()

    # ----- ViewPort -----

    @property
    def is_running(self) -> bool:
        return self._running

    def try_youtube_search(self, text: str, *, from_voice: bool = False) -> bool:
        if not self._running or not isinstance(text, str) or self.usesServerMusic():
            return False
        command = music_command(text)
        if command is None:
            return False
        action, query = command
        player = self._youtube_audio if self.usesYouTubeAudio() else self._youtube
        if action == "confirm":
            if player is self._youtube_audio:
                player.request_confirmation()
            elif player.pending:
                player.confirm()
            else:
                self.set_chat_text("Hãy tìm bài hát rồi nói “phát đi”.")
            return True
        if not query:
            self.set_chat_text("Bạn muốn tìm bài hát nào? Ví dụ: Tìm bài Nơi này có anh.")
            return True
        if from_voice:
            now = monotonic()
            previous = self._last_voice_search
            fingerprint = action + ":" + query.casefold()
            if previous and previous[0] == fingerprint and now - previous[1] < 2:
                return True
            self._last_voice_search = (fingerprint, now)
        if player is self._youtube_audio:
            if self._youtube.videoId or self._youtube.pending or self._youtube.busy:
                self._youtube.reset()
            self._youtube_audio.search(query, action == "play")
        elif self.youTubeInBrowser():
            opened = QDesktopServices.openUrl(QUrl(search_url(query)))
            self.set_chat_text(
                f"Đã mở tìm kiếm YouTube: {query}" if opened
                else "Không mở được trình duyệt mặc định."
            )
        else:
            self._youtube.search(query, action == "play")
            self.showYouTube.emit()
        return True

    @Slot(result=bool)
    def hasCustomXiaoZhiServer(self) -> bool:
        try:
            config = self._network_config or get_config()
            ota = config.get_config("SYSTEM_OPTIONS.NETWORK.OTA_VERSION_URL", "")
            host = (urlsplit(ota or "").hostname or "").lower()
        except (RuntimeError, ValueError):
            return False
        return bool(host and host not in {"xiaozhi.me", "tenclass.net"}
                    and not host.endswith((".xiaozhi.me", ".tenclass.net")))

    @Slot(result=bool)
    def usesServerMusic(self) -> bool:
        return self.hasCustomXiaoZhiServer() and self._mochi_settings.value(
            "youtube/useXiaoZhiServer", False, type=bool
        )

    @Slot(bool)
    def setServerMusic(self, enabled: bool) -> None:
        if enabled and not self.hasCustomXiaoZhiServer():
            return
        self._mochi_settings.setValue("youtube/useXiaoZhiServer", enabled)
        if enabled:
            self._youtube_audio.stop()
        else:
            self._main_model.set_server_track("")

    def handle_server_music(self, message: dict) -> None:
        if not self.usesServerMusic():
            return
        title = server_track_message(message)
        if title is not None:
            self._main_model.set_server_track(title)

    @Slot(result=bool)
    def youTubeInBrowser(self) -> bool:
        return self._mochi_settings.value("youtube/useExternalBrowser", False, type=bool)

    @Slot(bool)
    def setYouTubeInBrowser(self, enabled: bool) -> None:
        self._mochi_settings.setValue("youtube/useExternalBrowser", enabled)

    @Slot(result=bool)
    def usesYouTubeAudio(self) -> bool:
        return self._mochi_settings.value("youtube/nativeAudio", False, type=bool)

    @Slot(bool)
    def setYouTubeAudio(self, enabled: bool) -> None:
        self._mochi_settings.setValue("youtube/nativeAudio", enabled)
        if not enabled:
            self._youtube_audio.stop()

    @Property(QObject, constant=True)
    def youtubeAudio(self):
        return self._youtube_audio

    @Property(QObject, constant=True)
    def youtubePlayer(self):
        return self._youtube

    def set_chat_text(self, text: str) -> None:
        self._main_model.set_chat_text(text)

    def set_media_line(self, text: str) -> None:
        self._main_model.set_media_line(text)

    def set_emotion(self, emotion: str) -> None:
        self._main_model.set_face_emotion(emotion)
        url = self._emotion_service.get_emotion_url(emotion)
        self._main_model.set_emotion_url(url)

    def set_face_phase(self, phase: str) -> None:
        if phase in ("idle", "offline"):
            self._main_model.set_server_track("")
        self._main_model.set_face_phase(phase)

    def set_status(self, status: str, connected: bool = True) -> None:
        if not connected:
            self._main_model.set_server_track("")
        self._main_model.set_status(status, connected)

    def set_button_text(self, text: str) -> None:
        self._main_model.set_button_text(text)

    def set_auto_mode(self, auto_mode: bool) -> None:
        self._main_model.set_auto_mode(auto_mode)

    # ----- 设置 / 窗口 -----

    @property
    def main_model(self):
        return self._main_model

    @property
    def settings_model(self):
        return self._settings.settings_model

    @Slot(int, int, result=QPoint)
    def miniWindowPosition(self, width: int, height: int) -> QPoint:
        window = self._host.root_window()
        screen = window.screen()
        if screen is None:
            return window.position()
        area = screen.availableGeometry()
        return QPoint(
            area.x() + max(0, area.width() - width - 18),
            area.y() + max(0, area.height() - height - 18),
        )

    @Slot()
    def toggle_window(self):
        self._host.toggle_root_visible()
