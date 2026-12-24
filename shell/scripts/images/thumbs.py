#!/usr/bin/env python3
"""freedesktop thumbnails (~/.cache/thumbnails/large, 256 px) of the wallpapers in a folder.

Usage: thumbs.py DIR
Prints, one per line, the path of each file whose thumbnail already exists or was just created (existing
ones first). The wallpaper picker (modules/wallpaperSelector) only loads those, so it never asks for files
that don't exist. Missing ones are made in parallel with ImageMagick (videos: first frame with ffmpeg) and
carry Thumb::URI/MTime, so file managers use them too.
"""
import hashlib
import os
import subprocess
import sys
import urllib.parse
from concurrent.futures import ThreadPoolExecutor, as_completed

IMAGES = (".jpg", ".jpeg", ".png", ".webp", ".bmp", ".gif", ".avif", ".jxl")
VIDEOS = (".mp4", ".webm", ".mkv")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "thumbnails", "large")


def uri(path):
    # Same escaping as GLib (g_filename_to_uri): the md5 of this URI is the thumbnail name
    return "file://" + urllib.parse.quote(path, safe="/!$&'()*+,;=:@~")


def thumb_path(path):
    return os.path.join(CACHE, hashlib.md5(uri(path).encode()).hexdigest() + ".png")


def make(path):
    out = thumb_path(path)
    tmp = out + ".%d.tmp" % os.getpid()
    meta = ["-set", "Thumb::URI", uri(path), "-set", "Thumb::MTime", str(int(os.stat(path).st_mtime))]
    try:
        if path.lower().endswith(VIDEOS):
            frame = subprocess.run(["ffmpeg", "-loglevel", "error", "-ss", "1", "-i", path, "-frames:v", "1",
                                    "-f", "image2pipe", "-c:v", "png", "-"], capture_output=True, timeout=20).stdout
            if not frame:
                return None
            subprocess.run(["magick", "png:-", "-thumbnail", "256x256>", *meta, "png:" + tmp],
                           input=frame, check=True, capture_output=True, timeout=20)
        else:
            subprocess.run(["magick", path + "[0]", "-thumbnail", "256x256>", *meta, "png:" + tmp],
                           check=True, capture_output=True, timeout=30)
        os.replace(tmp, out)
        return path
    except (subprocess.SubprocessError, OSError):
        try:
            os.remove(tmp)
        except OSError:
            pass
        return None


def main():
    folder = sys.argv[1] if len(sys.argv) > 1 else "."
    try:
        names = sorted(os.listdir(folder))
    except OSError:
        return
    files = [os.path.join(folder, n) for n in names if n.lower().endswith(IMAGES + VIDEOS)]
    files = [f for f in files if os.path.isfile(f)]
    missing = []
    for f in files:
        t = thumb_path(f)
        # A thumbnail older than the file is useless (the wallpaper changed)
        if os.path.exists(t) and os.path.getmtime(t) >= os.path.getmtime(f):
            print(f, flush=True)
        else:
            missing.append(f)
    if not missing:
        return
    os.makedirs(CACHE, exist_ok=True)
    with ThreadPoolExecutor(max_workers=max(2, (os.cpu_count() or 4) // 2)) as pool:
        for job in as_completed([pool.submit(make, f) for f in missing]):
            if job.result():
                print(job.result(), flush=True)


if __name__ == "__main__":
    main()
