"""Resolve one public YouTube audio stream for the opt-in desktop player."""

import json
import re
import sys
import unicodedata


VIDEO_ID = re.compile(r"[A-Za-z0-9_-]{11}")


def words(text):
    normalized = unicodedata.normalize("NFD", text.casefold().replace("đ", "d"))
    return set(re.findall(r"[a-z0-9]+", "".join(c for c in normalized if not unicodedata.combining(c))))


def audio_stream(video):
    streams = video.streams.filter(only_audio=True, mime_type="audio/mp4")
    stream = streams.order_by("abr").desc().first()
    if stream:
        return {"video_id": video.video_id, "title": video.title, "url": stream.url}
    return None


def refresh(video_id):
    from pytubefix import YouTube

    if not VIDEO_ID.fullmatch(video_id):
        return None
    return audio_stream(YouTube("https://www.youtube.com/watch?v=" + video_id))


def resolve(query):
    from pytubefix import Search

    parts = re.split(r"\s+của\s+", query, maxsplit=1, flags=re.IGNORECASE)
    title = words(parts[0])
    artist = words(parts[1]) if len(parts) > 1 else set()
    if not title:
        return None
    for video in Search(" ".join(parts)).videos[:8]:
        name, channel = video.title, video.author
        if not title <= words(name) or not artist <= words(name + " " + channel):
            continue
        result = audio_stream(video)
        if result is not None:
            return result
    return None


if __name__ == "__main__":
    try:
        args = sys.argv[1:]
        result = refresh(args[1]) if len(args) == 2 and args[0] == "--refresh" else resolve(args[0])
        print(json.dumps(result, ensure_ascii=True))
    except Exception:
        # Do not log signed URLs or enable alternate access or authentication flows.
        sys.exit(1)
