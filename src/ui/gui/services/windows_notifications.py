"""Opt-in, local viewer for Windows notification-center toasts."""

import asyncio
import importlib
import json
from datetime import datetime
from importlib.metadata import PackageNotFoundError, version
import sys

from PySide6.QtCore import QObject, Property, QProcess, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QDesktopServices

from src.logging import get_logger

logger = get_logger()
_PREFIX = "windowsNotifications/"
_PACKAGES = (
    "winrt-Windows.ApplicationModel",
    "winrt-Windows.Foundation",
    "winrt-Windows.Foundation.Collections",
    "winrt-Windows.UI.Notifications",
    "winrt-Windows.UI.Notifications.Management",
)
_IDLE = "Bật theo dõi để nhận thông báo mới."


class _WindowsToastSource:
    def __init__(self):
        from winrt.runtime import ApartmentType, init_apartment, uninit_apartment
        from winrt.windows.ui.notifications import KnownNotificationBindings, NotificationKinds
        from winrt.windows.ui.notifications.management import (
            UserNotificationListener,
            UserNotificationListenerAccessStatus,
        )

        init_apartment(ApartmentType.SINGLE_THREADED)
        self.close = uninit_apartment
        try:
            self._listener = UserNotificationListener.current
            self._allowed = UserNotificationListenerAccessStatus.ALLOWED
            self._kind = NotificationKinds.TOAST
            self._binding = KnownNotificationBindings.toast_generic
        except Exception:
            self.close()
            raise

    async def request_access(self):
        return await self._listener.request_access_async() == self._allowed

    def allowed(self):
        return self._listener.get_access_status() == self._allowed

    async def snapshot(self):
        # Polling also works with desktop deployments where the WinRT change
        # event cannot be subscribed to from an unpackaged process.
        return await self._listener.get_notifications_async(self._kind)

    def text(self, item):
        binding = item.notification.visual.get_binding(self._binding)
        if binding is None:
            return "", ""
        values = [" ".join(value.text.split()) for value in binding.get_text_elements()]
        values = [value for value in values if value]
        if not values:
            return "", ""
        return values[0][:160], " · ".join(values[1:])[:500]


class WindowsNotifications(QObject):
    changed = Signal()

    def __init__(self, settings, tasks, can_speak, parent=None):
        super().__init__(parent)
        self._settings = settings
        self._tasks = tasks
        self._can_speak = can_speak
        self._windows = sys.platform == "win32"
        self._enabled = self._get("enabled", False, bool)
        self._read = self._get("read", False, bool)
        self._quiet_hours = self._get("quietHours", "", str)
        try:
            chosen = json.loads(self._get("apps", "{}", str))
        except ValueError:
            chosen = {}
        self._chosen = chosen if isinstance(chosen, dict) else {}
        self._apps = dict(self._chosen)
        self._inbox = []
        self._seen = {}
        self._voice = None
        self._task = None
        self._status = _IDLE
        self._process = QProcess(self)
        self._process.finished.connect(self._install_finished)
        self._process.errorOccurred.connect(self._install_error)
        self._install_timer = QTimer(self, singleShot=True, interval=120000)
        self._install_timer.timeout.connect(self._install_timeout)
        self._installed = self._has_dependencies()

    def _get(self, key, default, value_type):
        return self._settings.value(_PREFIX + key, default, type=value_type)

    def _set(self, key, value):
        self._settings.setValue(_PREFIX + key, value)

    def _has_dependencies(self):
        if not self._windows:
            return False
        try:
            return all(version(name) == "3.2.1" for name in _PACKAGES)
        except PackageNotFoundError:
            return False

    def _message(self, text):
        if self._status != text:
            self._status = text
            self.changed.emit()

    @Property(bool, constant=True)
    def supported(self):
        return self._windows

    @Property(bool, notify=changed)
    def installed(self):
        return self._installed

    @Property(bool, notify=changed)
    def installing(self):
        return self._process.state() != QProcess.ProcessState.NotRunning

    @Property(bool, notify=changed)
    def enabled(self):
        return self._enabled

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Property(bool, notify=changed)
    def readAloud(self):
        return self._read

    @Property(str, notify=changed)
    def quietHours(self):
        return self._quiet_hours

    @Property("QVariantList", notify=changed)
    def apps(self):
        return [
            {"id": app_id, "name": name, "selected": app_id in self._chosen}
            for app_id, name in sorted(self._apps.items(), key=lambda item: item[1].casefold())
        ]

    @Property("QVariantList", notify=changed)
    def inbox(self):
        return self._inbox

    @Slot()
    def install(self):
        if not self._windows or self._installed or self.installing:
            return
        packages = [name + "==3.2.1" for name in _PACKAGES]
        self._process.start("uv", ["pip", "install", "--python", sys.executable, *packages])
        self._install_timer.start()
        self._message("Đang cài bộ kết nối Windows…")
        self.changed.emit()

    def _install_finished(self, code, _exit_status):
        self._install_timer.stop()
        self._process.readAllStandardOutput()
        self._process.readAllStandardError()
        importlib.invalidate_caches()
        self._installed = self._has_dependencies()
        self._message("Đã cài. Bật theo dõi để cấp quyền." if code == 0 and self._installed
                      else "Cài bộ kết nối thất bại. Hãy thử lại.")
        self.changed.emit()

    def _install_error(self, error):
        if error == QProcess.ProcessError.FailedToStart:
            self._install_timer.stop()
            self._message("Không mở được uv để cài bộ kết nối.")
            self.changed.emit()

    def _install_timeout(self):
        self._process.kill()

    def start(self):
        if self._enabled:
            self._start_polling(request=False)

    @Slot(bool)
    def setEnabled(self, enabled):
        if enabled and not (self._windows and self._installed):
            return
        self._enabled = enabled
        self._set("enabled", enabled)
        if enabled:
            self._start_polling(request=True)
        else:
            self._stop_polling()
            self._message(_IDLE)
        self.changed.emit()

    @Slot()
    def requestAccess(self):
        if self._enabled:
            self._start_polling(request=True)

    @Slot()
    def openPrivacySettings(self):
        if self._windows:
            QDesktopServices.openUrl(QUrl("ms-settings:privacy-notifications"))

    @Slot(str, bool)
    def selectApp(self, app_id, selected):
        if app_id not in self._apps:
            return
        if selected:
            self._chosen[app_id] = self._apps[app_id]
        else:
            self._chosen.pop(app_id, None)
            self._inbox = [row for row in self._inbox if row["appId"] != app_id]
            self.stop_announcement()
        self._set("apps", json.dumps(self._chosen))
        self.changed.emit()

    @Slot(bool)
    def setReadAloud(self, enabled):
        self._read = enabled
        self._set("read", enabled)
        if not enabled:
            self.stop_announcement()
        self.changed.emit()

    @Slot(str, str, result=str)
    def setQuietHours(self, start, end):
        if not start and not end:
            self._quiet_hours = ""
        else:
            try:
                begin = datetime.strptime(start.strip(), "%H:%M").time()
                finish = datetime.strptime(end.strip(), "%H:%M").time()
            except ValueError:
                return "Nhập giờ theo dạng hh:mm (24 giờ)."
            if begin == finish:
                return "Giờ bắt đầu và kết thúc phải khác nhau."
            self._quiet_hours = f"{begin:%H:%M}–{finish:%H:%M}"
            if self._is_quiet():
                self.stop_announcement()
        self._set("quietHours", self._quiet_hours)
        self.changed.emit()
        return ""

    @Slot()
    def clearInbox(self):
        self._inbox = []
        self.changed.emit()

    def _is_quiet(self):
        if not self._quiet_hours:
            return False
        start, end = self._quiet_hours.split("–")
        now = datetime.now().strftime("%H:%M")
        return start <= now < end if start < end else now >= start or now < end

    def _start_polling(self, *, request):
        if self._windows and self._installed and (self._task is None or self._task.done()):
            self._task = self._tasks.spawn(self._poll(request), "windows:notifications")

    def _stop_polling(self):
        task, self._task = self._task, None
        if task is not None:
            task.cancel()
        self._seen.clear()
        self._inbox.clear()
        self.stop_announcement()

    async def close(self):
        task = self._task
        self._stop_polling()
        if task is not None:
            await asyncio.gather(task, return_exceptions=True)
        self._install_timer.stop()
        if self.installing:
            self._process.kill()
            self._process.waitForFinished(500)

    async def _poll(self, request):
        source = None
        try:
            source = _WindowsToastSource()
            if request and not source.allowed():
                self._message("Đang chờ bạn cấp quyền trên Windows…")
                await asyncio.wait_for(source.request_access(), 90)
            first = True
            while self._enabled and source.allowed():
                snapshot = await asyncio.wait_for(source.snapshot(), 12)
                if not self._enabled or not source.allowed():
                    break
                self._accept_snapshot(source, snapshot, first=first)
                first = False
                self._message("Đang theo dõi thông báo mới.")
                await asyncio.sleep(4)
            if self._enabled:
                self._inbox.clear()
                self.stop_announcement()
                self._message("Chưa có quyền. Cấp quyền rồi bật lại theo dõi.")
        except asyncio.CancelledError:
            raise
        except Exception as exc:
            # Do not log app names, message contents or COM error text.
            logger.info("Windows notification polling ended (%s)", type(exc).__name__)
            self._message("Chưa đọc được thông báo trên bản Windows này. Kiểm tra quyền rồi thử lại.")
        finally:
            if source is not None:
                source.close()

    def _accept_snapshot(self, source, snapshot, *, first):
        fresh = []
        apps_changed = False
        for item in snapshot:
            try:
                info = item.app_info
                app_id = info.app_user_model_id
                if not app_id:
                    continue
                if app_id not in self._apps:
                    try:
                        name = info.display_info.display_name or app_id
                    except (AttributeError, OSError):
                        name = app_id
                    self._apps[app_id] = name
                    apps_changed = True
                stamp = item.creation_time.timestamp()
                key = (item.id, stamp)
                known = key in self._seen
                self._seen[key] = None
                if known or first or app_id not in self._chosen:
                    continue
                title, body = source.text(item)
            except (AttributeError, OSError, ValueError):
                continue  # A toast can disappear before its contents are retrieved.
            if title or body:
                fresh.append({
                    "appId": app_id, "app": self._apps[app_id], "title": title,
                    "body": body, "time": datetime.fromtimestamp(stamp).strftime("%H:%M"),
                    "stamp": stamp,
                })
        if len(self._seen) > 2048:
            self._seen = dict(list(self._seen.items())[-2048:])
        if fresh:
            fresh.sort(key=lambda row: row["stamp"], reverse=True)
            self._inbox = (fresh + self._inbox)[:40]
            if self._read and not self._is_quiet() and self._can_speak():
                row = fresh[0]
                self._speak(". ".join(part for part in (row["app"], row["title"], row["body"]) if part))
        if apps_changed or fresh:
            self.changed.emit()

    def announce(self, text):
        if self._windows:
            self._speak(text)

    def _speak(self, text):
        try:
            if self._voice is None:
                from win32com.client import Dispatch

                self._voice = Dispatch("SAPI.SpVoice")
                try:
                    voices = self._voice.GetVoices("Language=42A")
                    if voices.Count:
                        self._voice.Voice = voices.Item(0)
                except Exception:
                    logger.info("Using the default Windows speech voice")
            # SAPI flags: asynchronous, discard an older reading, plain text.
            self._voice.Speak(text, 1 | 2 | 16)
        except Exception as exc:
            logger.info("Windows speech unavailable (%s)", type(exc).__name__)

    def stop_announcement(self):
        if self._voice is not None:
            try:
                self._voice.Speak("", 1 | 2 | 16)
            except Exception:
                pass
            self._voice = None
