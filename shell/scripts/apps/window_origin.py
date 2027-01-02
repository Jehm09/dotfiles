#!/usr/bin/env python3
"""Where a window comes from when its class says nothing (a game opened by a launcher shows up as `game.exe`).

  window_origin.py CLASS PID    prints {"steam": appid, "flatpak": app id, "icon": PNG path}, "" for what isn't known

steam and flatpak come from the process (only those two variables are read); icon is the one an X11 window carries, as
Wine games do, saved in the cache. Windows often set it a moment after opening, so it insists for a few seconds.
"""
import hashlib
import json
import os
import re
import struct
import subprocess
import sys
import time
import zlib
from pathlib import Path

CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "shell/window-icons"
MAX_SIDE = 512


def process_origin(pid):
    try:
        env = Path(f"/proc/{int(pid)}/environ").read_bytes().split(b"\0")
    except (OSError, ValueError):
        return "", ""
    found = dict(v.split(b"=", 1) for v in env if v.startswith((b"SteamAppId=", b"FLATPAK_ID=")))
    steam = found.get(b"SteamAppId", b"").decode(errors="replace")
    flatpak = found.get(b"FLATPAK_ID", b"").decode(errors="replace")
    return (steam if re.fullmatch(r"[1-9]\d*", steam) else ""), (flatpak if re.fullmatch(r"[\w.-]+", flatpak) else "")


def xprop(*args):
    try:
        run = subprocess.run(["xprop", *args], capture_output=True, text=True, errors="replace", timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return run.stdout if run.returncode == 0 else ""


def largest_icon(values):
    """_NET_WM_ICON is a list of (width, height, ARGB pixels...)."""
    best, i = None, 0
    while i + 2 <= len(values):
        w, h = values[i], values[i + 1]
        pixels = values[i + 2:i + 2 + w * h]
        if not (0 < w <= MAX_SIDE and 0 < h <= MAX_SIDE) or len(pixels) < w * h:
            break
        if best is None or w > best[0]:
            best = (w, h, pixels)
        i += 2 + w * h
    return best


def write_png(path, width, height, pixels):
    rgba = struct.pack(f">{len(pixels)}I", *(((p << 8) | (p >> 24)) & 0xFFFFFFFF for p in pixels))
    rows = b"".join(b"\0" + rgba[y * width * 4:(y + 1) * width * 4] for y in range(height))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(f".{os.getpid()}.tmp")
    tmp.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
    tmp.replace(path)


def window_icon(cls):
    for win in re.findall(r"0x[0-9a-f]+", xprop("-root", "_NET_CLIENT_LIST")):
        if cls not in re.findall(r'"([^"]*)"', xprop("-id", win, "WM_CLASS")):
            continue
        _, _, raw = xprop("-id", win, "-notype", "32c", "_NET_WM_ICON").partition("=")
        icon = largest_icon([int(n) for n in re.findall(r"\d+", raw)])
        if icon:
            path = CACHE / (hashlib.sha1(cls.encode()).hexdigest() + ".png")
            write_png(path, *icon)
            return str(path)
    return ""


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    cls, pid = sys.argv[1:]
    steam, flatpak = process_origin(pid)
    icon = window_icon(cls)
    for _ in range(3):
        if icon or not os.path.exists(f"/proc/{pid}"):
            break
        time.sleep(2)
        icon = window_icon(cls)
    print(json.dumps({"steam": steam, "flatpak": flatpak, "icon": icon}))


if __name__ == "__main__":
    main()
