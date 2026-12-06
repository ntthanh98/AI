import json
from unittest.mock import Mock

import pytest

pytest.importorskip("PySide6.QtMultimedia")

from PySide6.QtCore import QCoreApplication, QProcess, QUrl
from PySide6.QtMultimedia import QMediaPlayer

from src.ui.gui.services.youtube_audio import YouTubeAudio


VIDEO_ID = "abcdefghijk"
FRESH_URL = "https://new.googlevideo.com/videoplayback"


@pytest.fixture
def playing_audio():
    app = QCoreApplication.instance() or QCoreApplication([])
    audio = YouTubeAudio()
    audio._process = Mock()
    audio._process.state.return_value = QProcess.ProcessState.NotRunning
    audio._player = Mock()
    audio._player.mediaStatus.return_value = QMediaPlayer.MediaStatus.LoadingMedia
    audio._player.isSeekable.return_value = False
    audio._player.duration.return_value = 180000
    audio._title = "Nơi này có anh"
    audio._video_id = VIDEO_ID
    audio._remember_position(58000)
    audio._remember_duration(180000)
    yield audio
    audio.close()
    app.processEvents()


def start_recovery(audio):
    audio._playback_error(QMediaPlayer.Error.NetworkError, "network interruption")
    assert audio.reconnecting
    audio._retry_timer.stop()
    audio._refresh_stream()


def finish_refresh(audio, video_id=VIDEO_ID):
    audio._process.readAllStandardOutput.return_value = json.dumps(
        {"video_id": video_id, "title": audio.title, "url": FRESH_URL}
    ).encode()
    audio._finished(0, QProcess.ExitStatus.NormalExit)


def test_renews_the_same_track_and_waits_to_seek(playing_audio):
    audio = playing_audio
    start_recovery(audio)
    _, args = audio._process.start.call_args.args
    assert args[1:] == ["--refresh", VIDEO_ID]
    audio._remember_position(0)
    finish_refresh(audio)
    audio._player.setSource.assert_called_with(QUrl(FRESH_URL))
    audio._player.mediaStatus.return_value = QMediaPlayer.MediaStatus.LoadedMedia
    audio._media_status(QMediaPlayer.MediaStatus.LoadedMedia)
    assert audio.reconnecting
    audio._player.play.assert_not_called()

    audio._player.isSeekable.return_value = True
    audio._resume_if_ready()
    audio._resume_if_ready()
    audio._player.setPosition.assert_called_once_with(58000)
    audio._player.play.assert_called_once()
    assert not audio.reconnecting

    audio._playback_error(QMediaPlayer.Error.NetworkError, "interrupted again")
    audio._process.start.assert_called_once()
    assert not audio.title
    assert "Không nối lại được" in audio.message


def test_stop_during_refresh_does_not_restart_the_track(playing_audio):
    audio = playing_audio
    start_recovery(audio)
    audio.stop()
    finish_refresh(audio)
    audio._process.kill.assert_called()
    audio._player.play.assert_not_called()
    audio._player.setSource.assert_called_with(QUrl())
    assert not audio.title
    assert not audio.reconnecting


def test_refresh_refuses_a_different_video(playing_audio):
    audio = playing_audio
    start_recovery(audio)
    finish_refresh(audio, video_id="ABCDEFGHIJK")
    assert "Không nối lại được" in audio.message
    audio._player.play.assert_not_called()
    assert not audio.reconnecting


def test_recover_early_eof_but_not_normal_end(playing_audio):
    audio = playing_audio
    status = QMediaPlayer.MediaStatus.EndOfMedia
    audio._media_status(status)
    assert audio.reconnecting
    audio.stop()

    audio._title = "Nơi này có anh"
    audio._video_id = VIDEO_ID
    audio._remember_duration(180000)
    audio._remember_position(179000)
    audio._media_status(status)
    assert not audio.reconnecting
    assert not audio.title
    audio._process.start.assert_not_called()


def test_new_search_replaces_a_refresh(playing_audio, monkeypatch):
    audio = playing_audio
    monkeypatch.setattr(YouTubeAudio, "installed", property(lambda self: True))
    start_recovery(audio)
    audio._process.state.return_value = QProcess.ProcessState.Running
    audio.search("Lạc trôi", True)
    assert not audio.reconnecting
    assert not audio.title
    assert audio._process.start.call_count == 1

    audio._process.state.return_value = QProcess.ProcessState.NotRunning
    finish_refresh(audio)
    _, args = audio._process.start.call_args.args
    assert args[1:] == ["Lạc trôi"]
    assert audio._process.start.call_count == 2
    audio._player.play.assert_not_called()
    assert "Lạc trôi" in audio.message
