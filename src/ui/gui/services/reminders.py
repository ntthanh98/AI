"""Local one-time timers and reminders for the desktop window."""

import json
import math
from dataclasses import asdict, dataclass
from datetime import datetime
from time import time
from uuid import uuid4

from PySide6.QtCore import QObject, Property, QSettings, QTimer, Signal, Slot

from src.logging import get_logger

logger = get_logger()
_SETTINGS_KEY = "reminders/items-v1"
_DATE_FORMAT = "%d/%m/%Y"
_TIME_FORMAT = "%H:%M"


@dataclass(frozen=True)
class Reminder:
    id: str
    title: str
    due_at: float
    alerted: bool = False


class Reminders(QObject):
    changed = Signal()
    due = Signal(str, str)

    def __init__(self, settings: QSettings, parent=None):
        super().__init__(parent)
        self._settings = settings
        self._items = self._load()
        self._timer = QTimer(self, singleShot=True)
        self._timer.timeout.connect(self._check_due)

    def _load(self) -> list[Reminder]:
        try:
            rows = json.loads(self._settings.value(_SETTINGS_KEY, "[]", type=str))
            return [Reminder(**row) for row in rows]
        except (TypeError, ValueError):
            logger.warning("Could not read local reminders")
            return []

    def _store(self, items: list[Reminder]) -> bool:
        self._settings.setValue(
            _SETTINGS_KEY, json.dumps([asdict(item) for item in items])
        )
        self._settings.sync()
        if self._settings.status() != QSettings.Status.NoError:
            logger.warning("Could not save local reminders")
            return False
        self._items = items
        self.changed.emit()
        return True

    def start(self) -> None:
        self._check_due()

    def close(self) -> None:
        self._timer.stop()

    @Property("QVariantList", notify=changed)
    def items(self):
        rows = []
        for item in sorted(self._items, key=lambda item: (not item.alerted, item.due_at)):
            local = datetime.fromtimestamp(item.due_at)
            rows.append(
                {
                    "id": item.id,
                    "title": item.title,
                    "alerted": item.alerted,
                    "date": local.strftime(_DATE_FORMAT),
                    "time": local.strftime(_TIME_FORMAT),
                }
            )
        return rows

    @Property(int, notify=changed)
    def dueCount(self):
        return sum(item.alerted for item in self._items)

    @Slot(str, int, result=str)
    def saveTimer(self, title: str, minutes: int) -> str:
        if not 1 <= minutes <= 525600:
            return "Nhập số phút từ 1 đến 525600."
        return self._save("", title.strip() or "Hẹn giờ", time() + minutes * 60)

    @Slot(str, str, str, str, result=str)
    def saveSchedule(self, item_id: str, title: str, day: str, clock: str) -> str:
        try:
            local = datetime.strptime(
                f"{day.strip()} {clock.strip()}", f"{_DATE_FORMAT} {_TIME_FORMAT}"
            )
            due_at = local.timestamp()
            if datetime.fromtimestamp(due_at) != local:
                raise ValueError
        except (ValueError, OSError, OverflowError):
            return "Nhập ngày dd/mm/yyyy và giờ hh:mm (24 giờ)."
        return self._save(item_id, title.strip(), due_at)

    def _save(self, item_id: str, title: str, due_at: float) -> str:
        if not title:
            return "Nhập nội dung nhắc việc."
        if due_at <= time():
            return "Chọn thời điểm trong tương lai."
        if item_id and not any(
            item.id == item_id and not item.alerted for item in self._items
        ):
            return "Lịch này đã đổi trạng thái. Hãy tạo lịch mới."
        items = [item for item in self._items if item.id != item_id]
        items.append(Reminder(item_id or uuid4().hex, title[:100], due_at))
        if not self._store(items):
            return "Không lưu được lịch trên máy."
        self._check_due()
        return ""

    @Slot(str, result=str)
    def remove(self, item_id: str) -> str:
        items = [item for item in self._items if item.id != item_id]
        if not self._store(items):
            return "Không lưu được thay đổi trên máy."
        self._check_due()
        return ""

    @Slot()
    def _check_due(self) -> None:
        now = time()
        newly_due = sorted(
            (item for item in self._items if not item.alerted and item.due_at <= now),
            key=lambda item: item.due_at,
        )
        if newly_due:
            items = [
                Reminder(
                    item.id, item.title, item.due_at, item.alerted or item.due_at <= now
                )
                for item in self._items
            ]
            if not self._store(items):
                self._timer.start(30000)
                return
            title = newly_due[0].title
            if len(newly_due) > 1:
                title += f" và {len(newly_due) - 1} mục khác."
            self.due.emit("Đào · Đến giờ nhắc", title)
        next_due = min(
            (item.due_at for item in self._items if not item.alerted), default=None
        )
        if next_due is None:
            self._timer.stop()
        else:
            # Periodically recheck wall time after sleep or clock adjustments.
            self._timer.start(max(1, math.ceil(min(30, next_due - time()) * 1000)))
