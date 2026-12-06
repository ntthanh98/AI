from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock

import pytest

from src.bootstrap.adapters import PluginCommandsAdapter
from src.bootstrap.session import ConversationSession
from src.constants.constants import AbortReason, DeviceState, ListeningMode
from src.core.event_bus import EventBus, Events
from src.core.protocol_manager import ProtocolManager
from src.core.state_manager import StateManager
from src.plugins.ui import UIPlugin


@pytest.mark.asyncio
@pytest.mark.parametrize(
    ("handled_locally", "native_audio", "suppress"),
    [(True, True, True), (True, False, False), (False, True, False)],
)
async def test_local_voice_music_filters_late_server_audio(
    monkeypatch, handled_locally, native_audio, suppress
):
    bus = EventBus()
    state = StateManager(bus)
    protocol = ProtocolManager(bus)
    sent = SimpleNamespace(
        is_audio_channel_opened=lambda: True,
        send_start_listening=AsyncMock(return_value=True),
        send_stop_listening=AsyncMock(return_value=True),
        send_abort_speaking=AsyncMock(return_value=True),
    )
    protocol._protocol = sent
    audio = SimpleNamespace(aec_active=True, clear_audio_queue=AsyncMock())
    session = ConversationSession(state, protocol, audio=audio)
    session.bind_events(bus)

    ui = UIPlugin(mode="gui")
    ui.viewport = SimpleNamespace(
        try_youtube_search=Mock(return_value=handled_locally),
        usesYouTubeAudio=lambda: native_audio,
    )
    ui._cmd = PluginCommandsAdapter(SimpleNamespace(session=session))
    bus.on(Events.SESSION_MESSAGE, ui.on_incoming_json)
    forwarded = []

    def capture_incoming_json(coro, name):
        forwarded.append(coro)

    monkeypatch.setattr(protocol, "_spawn", capture_incoming_json)
    assert await session.start_listening(ListeningMode.REALTIME)
    protocol._on_incoming_json({"type": "tts", "state": "start"})
    await forwarded.pop()
    protocol._enqueue_audio(b"server audio already queued")

    text = "Đào ơi, phát bài Lạc trôi của Sơn Tùng"
    await bus.emit(Events.INCOMING_JSON, {"type": "stt", "text": text})
    ui.viewport.try_youtube_search.assert_called_once_with(text, from_voice=True)

    late_start = {"type": "tts", "state": "start"}
    protocol._on_incoming_json(late_start)
    protocol._enqueue_audio(b"late server audio")
    if suppress:
        assert not forwarded
        assert protocol._audio_queue.empty()
        sent.send_stop_listening.assert_awaited_once()
        sent.send_abort_speaking.assert_awaited_once_with(AbortReason.USER_INTERRUPTION)
        audio.clear_audio_queue.assert_awaited_once()
        await bus.emit(Events.INCOMING_JSON, late_start)
        assert not session.is_speaking()
        assert state.device_state == DeviceState.IDLE

        assert await session.start_listening(ListeningMode.MANUAL)
        protocol._on_incoming_json(late_start)
        await forwarded.pop()
        protocol._enqueue_audio(b"new turn")
        assert protocol._audio_queue.get_nowait() == b"new turn"
        assert session.is_speaking()
    else:
        await forwarded.pop()
        sent.send_abort_speaking.assert_not_awaited()
        audio.clear_audio_queue.assert_not_awaited()
        assert protocol._audio_queue.qsize() == 2
        assert session.is_speaking()
