from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock

import pytest

pytest.importorskip("PySide6.QtCore")

from PySide6.QtCore import QCoreApplication, QProcess

from src.plugins.ui import UIPlugin
from src.ui.gui.services.update_status import UpdateOffer, UpdateStatus


REMOTE = "https://github.com/example/dao.git"
INSTALLED = "a" * 40
AVAILABLE = "b" * 40
REPLACEMENT = "c" * 40


@pytest.fixture
def status(tmp_path):
    app = QCoreApplication.instance() or QCoreApplication([])
    (tmp_path / "Mochi-Update-URL.txt").write_text(REMOTE, encoding="utf-8")
    update = UpdateStatus(tmp_path / "client")
    update._process.state = Mock(return_value=QProcess.ProcessState.NotRunning)
    update._process.readAllStandardOutput = Mock()
    update._run = Mock()
    yield update
    update.close()
    app.processEvents()


def simulate_check_result(status, target=AVAILABLE):
    status._step = "local"
    status._process.readAllStandardOutput.return_value = INSTALLED.encode()
    status._finished(0, None)
    status._step = "remote"
    status._process.readAllStandardOutput.return_value = (
        target + "\trefs/heads/mochi-release\n"
    ).encode()
    status._finished(0, None)


def announce(status):
    status.check()
    simulate_check_result(status)
    assert status.hasUpdate and not status.awaitingReply
    assert status.prompt_if_available()
    assert status.awaitingReply
    assert not status.take_voice_reply("OK")
    assert status.arm_voice_reply()


@pytest.mark.parametrize("answer", ["OK.", "Đồng ý!", "Cập nhật", "Làm đi.", "Đào ơi, OK cập nhật!"])
def test_agreement_only_after_prompt_and_fetches_confirmed_release(status, answer):
    assert not status.take_voice_reply(answer)
    assert not status.busy
    announce(status)

    assert status.take_voice_reply(answer)
    assert not status.awaitingReply
    assert not status.take_voice_reply(answer)
    assert not status.busy
    status.finish_voice_reply()
    assert status.busy
    simulate_check_result(status)
    assert status.stage == "download"
    status._run.assert_called_with("fetch", ["fetch", "--no-tags", REMOTE, AVAILABLE])


@pytest.mark.parametrize("answer", ["OK, phát nhạc", "Đừng cập nhật", "Hôm nay có gì cập nhật không?", "Tìm bài Làm đi"])
def test_unrelated_sentence_returns_to_normal_flow_and_closes_offer(status, answer):
    announce(status)
    assert not status.take_voice_reply(answer)
    assert not status.take_voice_reply("OK")
    assert status.hasUpdate and not status.awaitingReply
    assert not status.busy


def test_defer_and_expiry_leave_icon_highlighted_without_repeating(status):
    announce(status)
    assert status.take_voice_reply("Để sau.")
    status.finish_voice_reply()
    assert status.hasUpdate and not status.awaitingReply
    assert not status.prompt_if_available()
    assert not status.busy

    status._set_offer(UpdateOffer(REMOTE, INSTALLED, REPLACEMENT))
    assert status.prompt_if_available()
    status._reply_timer.timeout.emit()
    assert status.hasUpdate and not status.awaitingReply
    assert not status.take_voice_reply("OK")


def test_replacement_requires_new_confirmation(status):
    announce(status)
    assert status.take_voice_reply("OK")
    status.finish_voice_reply()
    simulate_check_result(status, REPLACEMENT)
    assert status.stage == ""
    assert not status.busy
    assert status._run.call_args[0][0] == "remote"
    assert status.prompt_if_available()


@pytest.mark.asyncio
async def test_ui_routes_only_recognized_reply_to_updater_after_voice_handoff(status):
    announce(status)
    order = []
    plugin = UIPlugin("gui")
    music = Mock(return_value=False)
    plugin.viewport = SimpleNamespace(
        take_update_reply=status.take_voice_reply,
        finish_update_reply=lambda: order.append("apply"),
        try_youtube_search=music,
    )
    plugin._cmd = SimpleNamespace(
        finish_local_voice_command=AsyncMock(side_effect=lambda: order.append("voice done"))
    )
    await plugin.on_incoming_json({"type": "stt", "text": "OK"})
    assert order == ["voice done", "apply"]
    music.assert_not_called()

    await plugin.on_incoming_json({"type": "stt", "text": "OK"})
    music.assert_called_once_with("OK", from_voice=True)
    plugin._cmd.finish_local_voice_command.assert_awaited_once()
