"""Recognize explicit Vietnamese music search commands and build a YouTube URL."""

import re
import unicodedata
from urllib.parse import urlencode

_INVOCATION = re.compile(r"^(?:[êe]i\s+)?(?:mochi|đào|dao)\b(?:[\s,]+(?:ơi|oi)\b)?[\s,!.?:-]*", re.IGNORECASE)
_MUSIC_COMMAND = re.compile(
    r"^(?P<action>tìm(?:\s+kiếm)?|mở|phát)\s+(?:giúp\s+(?:tôi|mình)\s+)?"
    r"(?:bài(?!\s+(?:tập|viết|học)\b)(?:\s+hát)?|ca\s+khúc|nhạc)(?=\s|[,.:!?]|$)[\s,.:!?]*",
    re.IGNORECASE,
)
_CONFIRM = re.compile(
    r"(?:(?:đồng\s+ý\s+)?phát|(?:mở|bật)(?=\s))(?:\s+(?:(?:bài(?:\s+(?:hát|nhạc))?|ca\s+khúc|nhạc)"
    r"(?:\s+(?:này|đó|ấy|(?:vừa|mới)\s+tìm(?:\s+được)?))?|nó))?"
    r"(?:\s+(?:đi|luôn|nhé|nha))*",
    re.IGNORECASE,
)
_SEARCH = re.compile(r"^tìm(?:\s+kiếm)?(?=\s|$)\s*", re.IGNORECASE)
_YOUTUBE = re.compile(r"\s+(?:trên\s+)?you\s*tube\s*$", re.IGNORECASE)


def music_command(text: str) -> tuple[str, str] | None:
    """Parse a music request or an explicit confirmation."""
    words = " ".join(unicodedata.normalize("NFC", text).split())
    words = _INVOCATION.sub("", words).rstrip(" .!?")
    words, explicit_site = _YOUTUBE.subn("", words)
    if _CONFIRM.fullmatch(words):
        return "confirm", ""
    command = _MUSIC_COMMAND.match(words) or (_SEARCH.match(words) if explicit_site else None)
    if command is None:
        return None
    action = "play" if command.groupdict().get("action", "").casefold() in {"phát", "mở"} else "find"
    return action, words[command.end():].strip(' ,.!?:"“”')[:240]


def music_query(text: str) -> str | None:
    command = music_command(text)
    return command[1] if command and command[0] != "confirm" else None


def search_url(query: str, *, compact: bool = False) -> str:
    host = "m.youtube.com" if compact else "www.youtube.com"
    return f"https://{host}/results?" + urlencode({"search_query": query})
