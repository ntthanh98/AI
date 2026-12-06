import json
from types import SimpleNamespace
from unittest.mock import Mock

import pytest

pytest.importorskip("PySide6.QtMultimedia")

from PySide6.QtCore import QCoreApplication, QProcess, QUrl

from src.ui.gui.manager import GuiViewManager
from src.ui.gui.services.youtube_audio import YouTubeAudio
from src.ui.gui.services.youtube_search import music_command


@pytest.mark.parametrize(
    "spoken",
    [
        "Đào ơi, phát bài hát đó đi.",
        "Phát nhạc đi",
        "Bật bài vừa tìm được nhé",
        "Mở bài đó trên YouTube",
        "Đồng ý phát",
    ],
)
def test_phrases_refer_to_pending_track(spoken):
    assert music_command(spoken) == ("confirm", "")


def test_explicit_search_and_play_keep_the_title_and_artist():
    assert music_command("Đào ơi, tìm bài Nơi này có anh") == ("find", "Nơi này có anh")
    assert music_command("Phát bài Lạc trôi của Sơn Tùng") == (
        "play", "Lạc trôi của Sơn Tùng"
    )
    assert music_command("Bật Wi-Fi") is None


@pytest.mark.parametrize("confirm_before_result", [True, False])
def test_confirmation_plays_one_result_without_a_second_search(
    confirm_before_result, monkeypatch
):
    app = QCoreApplication.instance() or QCoreApplication([])
    audio = YouTubeAudio()
    source = "https://example.googlevideo.com/videoplayback"
    title = "Nơi này có anh"
    audio._process = Mock()
    audio._process.state.return_value = QProcess.ProcessState.NotRunning
    audio._process.readAllStandardOutput.return_value = json.dumps(
        {"title": title, "url": source, "video_id": "abcdefghijk"}
    ).encode()
    audio._player = Mock()
    monkeypatch.setattr(YouTubeAudio, "installed", property(lambda self: True))
    view = SimpleNamespace(
        _running=True,
        _last_voice_search=None,
        _youtube_audio=audio,
        _youtube=SimpleNamespace(videoId="", pending=False, busy=False),
        usesYouTubeAudio=lambda: True,
        usesServerMusic=lambda: False,
    )

    def say(text):
        assert GuiViewManager.try_youtube_search(view, text, from_voice=True)

    try:
        say(f"Đào ơi, tìm bài {title}")
        assert audio.busy
        audio._player.reset_mock()
        if confirm_before_result:
            say("Phát nhạc đi")
            audio._player.play.assert_not_called()
        audio._finished(0, QProcess.ExitStatus.NormalExit)
        if not confirm_before_result:
            assert audio.pending
            assert title in audio.message
            audio._player.play.assert_not_called()
            say("Đào ơi, phát bài hát đó đi.")
        say("Phát đi")

        assert not audio.pending
        assert audio.title == title
        audio._process.start.assert_called_once()
        audio._player.setSource.assert_called_once_with(QUrl(source))
        audio._player.play.assert_called_once()
    finally:
        audio.close()
        app.processEvents()


def test_confirmation_without_a_result_stays_local():
    audio = Mock()
    view = SimpleNamespace(
        _running=True,
        _youtube_audio=audio,
        _youtube=None,
        usesYouTubeAudio=lambda: True,
        usesServerMusic=lambda: False,
    )
    assert GuiViewManager.try_youtube_search(view, "Phát bài đó", from_voice=True)
    audio.request_confirmation.assert_called_once()
    audio.search.assert_not_called()
