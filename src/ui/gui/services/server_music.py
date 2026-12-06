"""Playback metadata for the Vietnamese Xiaozhi CE audio protocol."""


def server_track_message(message: dict) -> str | None:
    """Return a title, an empty string to clear playback, or None for other events.

    CE sends a titled TTS start for music. Its normal speech starts carry no
    text, and the music-note prefix is stripped by some server builds.
    """
    if message.get("type") not in ("tts", "music"):
        return None
    state = message.get("state")
    if state == "stop":
        return ""
    if state != "start":
        return None
    title = message.get("title") or message.get("text")
    if not isinstance(title, str):
        return ""
    return title.strip().removeprefix("🎵").strip()[:240]
