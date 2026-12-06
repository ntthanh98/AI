from datetime import datetime
from types import SimpleNamespace
from unittest.mock import Mock

import pytest

pytest.importorskip("PySide6.QtCore")

from PySide6.QtCore import QCoreApplication, QSettings

from src.ui.gui.services import windows_notifications
from src.ui.gui.services.windows_notifications import WindowsNotifications


@pytest.fixture
def service(tmp_path):
    app = QCoreApplication.instance() or QCoreApplication([])
    settings = QSettings(str(tmp_path / "notifications.ini"), QSettings.Format.IniFormat)
    instance = WindowsNotifications(settings, None, lambda: True)
    yield instance, settings
    app.processEvents()


def toast(app, item_id):
    return SimpleNamespace(
        id=item_id,
        creation_time=datetime(2027, 1, 15, 8, item_id),
        app_info=SimpleNamespace(
            app_user_model_id=app,
            display_info=SimpleNamespace(display_name=app.upper()),
        ),
        title=f"Tin nhắn {item_id}",
    )


def test_only_future_notifications_from_selected_apps_are_read(service):
    model, settings = service
    model._speak = Mock()
    model.setReadAloud(True)
    source = SimpleNamespace(text=Mock(side_effect=lambda item: (item.title, "Nội dung")))
    old = toast("teams", 1)
    other = toast("edge", 2)
    model._accept_snapshot(source, [old, other], first=True)
    source.text.assert_not_called()
    model.selectApp("teams", True)
    assert model.inbox == []

    new = toast("teams", 3)
    unselected = toast("edge", 4)
    model._accept_snapshot(source, [old, other, new, unselected], first=False)
    model._accept_snapshot(source, [old, other, new, unselected], first=False)
    source.text.assert_called_once_with(new)
    model._speak.assert_called_once_with("TEAMS. Tin nhắn 3. Nội dung")
    assert len(model.inbox) == 1

    restored = WindowsNotifications(settings, None, lambda: True)
    assert restored.apps == [{"id": "teams", "name": "TEAMS", "selected": True}]
    assert restored.inbox == []
    model.selectApp("teams", False)
    assert model.inbox == []


def test_quiet_hours_across_midnight_keep_the_inbox_silent(service, monkeypatch):
    model, _ = service

    class Night(datetime):
        @classmethod
        def now(cls):
            return cls(2027, 1, 15, 23, 59)

    monkeypatch.setattr(windows_notifications, "datetime", Night)
    model._speak = Mock()
    model.setReadAloud(True)
    assert model.setQuietHours("99:00", "07:00")
    assert not model.setQuietHours("22:00", "07:00")
    model._apps["teams"] = "TEAMS"
    model.selectApp("teams", True)
    source = SimpleNamespace(text=lambda item: (item.title, ""))
    model._accept_snapshot(source, [toast("teams", 5)], first=False)
    assert len(model.inbox) == 1
    model._speak.assert_not_called()


@pytest.mark.asyncio
async def test_permission_revocation_stops_polling_and_clears_content(service, monkeypatch):
    model, _ = service
    model._enabled = True

    class Source:
        closed = False

        async def request_access(self):
            return False

        def allowed(self):
            return False

        def close(self):
            self.closed = True

    source = Source()
    monkeypatch.setattr(windows_notifications, "_WindowsToastSource", lambda: source)
    model._inbox = [{"title": "Old"}]
    await model._poll(request=True)
    assert source.closed
    assert model.inbox == []
    assert "Chưa có quyền" in model.status
