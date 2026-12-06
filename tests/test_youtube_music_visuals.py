from unittest.mock import Mock

import numpy as np
import pytest

pytest.importorskip("PySide6.QtMultimedia")

from PySide6.QtCore import QByteArray, QCoreApplication
from PySide6.QtMultimedia import QAudioBuffer, QAudioFormat, QMediaPlayer

from src.ui.gui.services import youtube_audio
from src.ui.gui.services.youtube_audio import YouTubeAudio


def audio_buffer(samples, sample_format):
    fmt = QAudioFormat()
    fmt.setSampleRate(48000)
    fmt.setChannelCount(samples.shape[1])
    fmt.setSampleFormat(sample_format)
    return QAudioBuffer(QByteArray(samples.tobytes()), fmt)


def test_pcm_snapshot_uses_both_channels_and_recognizes_unsigned_silence():
    frames = np.tile([12000, -12000], (480, 1)).astype(np.int16)
    level, points = youtube_audio._music_snapshot(
        audio_buffer(frames, QAudioFormat.SampleFormat.Int16)
    )
    assert level > 0.8
    assert max(map(abs, points)) > 0.3

    silence = np.full((480, 1), 128, dtype=np.uint8)
    assert youtube_audio._music_snapshot(
        audio_buffer(silence, QAudioFormat.SampleFormat.UInt8)
    ) == (0.0, [0.0])
    assert youtube_audio._music_snapshot(QAudioBuffer()) is None


def test_song_visuals_follow_pcm_and_clear_on_pause_or_stop(monkeypatch):
    app = QCoreApplication.instance() or QCoreApplication([])
    player = YouTubeAudio()
    clock = Mock(return_value=1.0)
    monkeypatch.setattr(youtube_audio, "monotonic", clock)
    states = QMediaPlayer.PlaybackState
    loud = np.full((480, 1), -0.3, dtype=np.float32)
    buffer = audio_buffer(loud, QAudioFormat.SampleFormat.Float)
    try:
        player._title = "Test track"
        player._visual_state_changed(states.PlayingState)
        player._receive_music_buffer(buffer)
        player._publish_visuals()
        assert player.visualActive
        assert player.mouthLevel > 0.5
        assert player.waveform[:-1] == [0.0] * 63
        assert player.waveform[-1] == pytest.approx(-0.3)

        clock.return_value = 1.3
        for _ in range(10):
            player._publish_visuals()
        assert player.mouthLevel == 0.0
        assert player.waveform == [0.0] * 64

        player._visual_state_changed(states.PausedState)
        player._receive_music_buffer(buffer)
        assert not player.visualActive
        assert player.waveform == []

        player._visual_state_changed(states.PlayingState)
        player._receive_music_buffer(buffer)
        player.stop()
        assert not player.visualActive
        assert player.mouthLevel == 0.0
        assert player.waveform == []
    finally:
        player.close()
        app.processEvents()
