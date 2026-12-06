"""Recognize explicit Vietnamese music search commands and build a YouTube URL."""

import re
import unicodedata
from urllib.parse import urlencode

_INVOCATION = re.compile(r"^(?:[êe]i\s+)?(?:mochi|đào|dao)\b(?:[\s,]+(?:ơi|oi)\b)?[\s,!.?:-]*", re.IGNORECASE)
_MUSIC_COMMAND = re.compile(
    r"^(?:tìm(?:\s+kiếm)?|mở|phát)\s+(?:giúp\s+(?:tôi|mình)\s+)?"
    r"(?:bài(?:\s+hát)?|ca\s+khúc|nhạc)(?=\s|[,.:!?]|$)[\s,.:!?]*",
    re.IGNORECASE,
)
_SEARCH = re.compile(r"^tìm(?:\s+kiếm)?(?=\s|$)\s*", re.IGNORECASE)
_YOUTUBE = re.compile(r"\s+(?:trên\s+)?you\s*tube\s*$", re.IGNORECASE)


def music_query(text: str) -> str | None:
    """Return None for normal conversation, or an empty string for a missing title."""
    words = " ".join(unicodedata.normalize("NFC", text).split())
    words = _INVOCATION.sub("", words).rstrip(" .!?")
    words, explicit_site = _YOUTUBE.subn("", words)
    command = _MUSIC_COMMAND.match(words) or (_SEARCH.match(words) if explicit_site else None)
    if command is None:
        return None
    return words[command.end():].strip(' ,.!?:"“”')[:240]


def search_url(query: str, *, compact: bool = False) -> str:
    host = "m.youtube.com" if compact else "www.youtube.com"
    return f"https://{host}/results?" + urlencode({"search_query": query})
