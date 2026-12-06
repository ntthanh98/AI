"""Install a downloaded release after the GUI process exits, then reopen Mochi."""

import ctypes
import os
from pathlib import Path
import subprocess
import sys
import time


def wait_for_exit(pid: int) -> bool:
    if os.name == "nt":
        from ctypes import wintypes

        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.OpenProcess.argtypes = (wintypes.DWORD, wintypes.BOOL, wintypes.DWORD)
        kernel.OpenProcess.restype = wintypes.HANDLE
        kernel.WaitForSingleObject.argtypes = (wintypes.HANDLE, wintypes.DWORD)
        kernel.WaitForSingleObject.restype = wintypes.DWORD
        kernel.CloseHandle.argtypes = (wintypes.HANDLE,)
        handle = kernel.OpenProcess(0x00100000, False, pid)
        if not handle:
            return ctypes.get_last_error() == 87  # Process already exited.
        try:
            return kernel.WaitForSingleObject(handle, 25000) == 0
        finally:
            kernel.CloseHandle(handle)

    deadline = time.monotonic() + 25
    while time.monotonic() < deadline:
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        except PermissionError:
            return False
        time.sleep(0.15)
    return False


def apply_release(client: Path, installed: str, target: str) -> bool:
    def git(*args):
        return subprocess.run(
            ["git", "-c", "core.hooksPath=.git/mochi-no-hooks", *args],
            cwd=client, capture_output=True, text=True, check=True, timeout=25,
        ).stdout.strip()

    try:
        if git("rev-parse", "HEAD") != installed or git("status", "--porcelain", "--untracked-files=no"):
            return False
        git("merge-base", "--is-ancestor", installed, target)
        git("merge", "--ff-only", "--no-edit", target)
        return git("rev-parse", "HEAD") == target
    except (OSError, subprocess.SubprocessError):
        return False


if __name__ == "__main__":
    client_path, parent_pid, old_commit, new_commit, *app_args = sys.argv[1:]
    client = Path(client_path)
    if wait_for_exit(int(parent_pid)):
        outcome = "success" if apply_release(client, old_commit, new_commit) else "failed"
        subprocess.Popen(
            [sys.executable, str(client / "main.py"), *app_args],
            cwd=client,
            env={**os.environ, "MOCHI_UPDATE_RESULT": outcome},
        )
