#!/usr/bin/env python3
"""Miniaturas freedesktop (~/.cache/thumbnails/large, 256 px) de los fondos de una carpeta.

Uso: thumbs.py DIR
Imprime, una por línea, la ruta de cada archivo cuya miniatura ya existe o se acaba de crear (primero las
que ya estaban). El selector de fondos (modules/wallpaperSelector) solo carga esas: así no pide archivos
que no existen. Las que faltan se hacen en paralelo con ImageMagick (videos: primer cuadro con ffmpeg) y
llevan Thumb::URI/MTime, así que también las usan los gestores de archivos.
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
    # Mismo escape que GLib (g_filename_to_uri): el md5 de esta URI es el nombre de la miniatura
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
        # Una miniatura más vieja que el archivo no sirve (el fondo cambió)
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
