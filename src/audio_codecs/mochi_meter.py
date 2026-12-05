"""Small output-level snapshot shared by the audio callback and Qt UI."""

import time

import numpy as np

_snapshot = (0.0, 0.0)


def update_playback_level(samples: np.ndarray) -> None:
    global _snapshot
    if samples.size:
        rms = float(np.sqrt(np.mean(np.square(samples[::8]))))
        _snapshot = (time.monotonic(), min(1.0, rms * 7.0))


def playback_level() -> float:
    timestamp, level = _snapshot
    return level if time.monotonic() - timestamp < 0.2 else 0.0
