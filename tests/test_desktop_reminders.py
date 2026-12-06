from datetime import datetime

import pytest

pytest.importorskip("PySide6.QtCore")

from PySide6.QtCore import QCoreApplication, QSettings

from src.ui.gui.services import reminders
from src.ui.gui.services.reminders import Reminders


@pytest.fixture
def local_reminders(tmp_path, monkeypatch):
    app = QCoreApplication.instance() or QCoreApplication([])
    now = [datetime(2027, 1, 15, 19, 45).timestamp()]
    monkeypatch.setattr(reminders, "time", lambda: now[0])
    path = str(tmp_path / "reminders.ini")

    def reopen():
        return Reminders(QSettings(path, QSettings.Format.IniFormat))

    yield reopen, now
    app.processEvents()


def test_timer_fires_once_and_can_be_acknowledged_after_reopening(local_reminders):
    reopen, now = local_reminders
    original = reopen()
    assert not original.saveTimer("Kiểm tra lò", 5)
    item_id = original.items[0]["id"]
    assert original.items[0]["time"] == "19:50"
    original.close()

    now[0] += 485
    reopened = reopen()
    alerts = []
    reopened.due.connect(lambda title, body: alerts.append(body))
    reopened.start()
    reopened._check_due()
    assert alerts == ["Kiểm tra lò"]
    assert reopened.dueCount == 1

    second = reopen()
    second.due.connect(lambda title, body: alerts.append(body))
    second.start()
    assert alerts == ["Kiểm tra lò"]
    assert second.dueCount == 1
    assert not second.remove(item_id)
    assert not reopen().items
    reopened.close()
    second.close()


def test_schedule_can_be_edited_canceled_and_validated(local_reminders):
    reopen, now = local_reminders
    service = reopen()
    assert service.saveTimer("", 0)
    assert service.saveSchedule("", "Một lịch", "31/02/2027", "20:00")
    assert service.saveSchedule("", "Một lịch", "15/01/2027", "19:00")
    assert not service.saveSchedule("", "Trả lời khách", "15/01/2027", "20:00")
    [row] = service.items
    assert not service.saveSchedule(row["id"], "Gọi khách", "15/01/2027", "21:00")
    assert service.items == [
        {"id": row["id"], "title": "Gọi khách", "alerted": False, "date": "15/01/2027", "time": "21:00"}
    ]
    assert not service.remove(row["id"])
    now[0] += 5000
    service._check_due()
    assert service.dueCount == 0
    service.close()
