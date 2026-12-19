#!/usr/bin/env python3
"""Apps por defecto (Settings → Default apps).

  default_apps.py state               JSON: categorías con su app actual por tipo, apps instaladas y tus overrides
  default_apps.py lookup QUERY        JSON: tipos que coinciden con una extensión o MIME (".md", "webp", "magnet")
  default_apps.py set APP.desktop MIME...   la deja por defecto (escribe ~/.config/mimeapps.list con xdg-mime)

La app actual se resuelve como xdg-mime/gio: mimeapps.list en orden y, si apunta a una app que ya no está
instalada, se salta; al final, la primera de mimeinfo.cache.
"""
import configparser
import json
import os
import re
import subprocess
import sys

HOME = os.path.expanduser("~")
CONFIG_HOME = os.environ.get("XDG_CONFIG_HOME", f"{HOME}/.config")
DATA_HOME = os.environ.get("XDG_DATA_HOME", f"{HOME}/.local/share")
CONFIG_DIRS = os.environ.get("XDG_CONFIG_DIRS", "/etc/xdg").split(":")
DATA_DIRS = [DATA_HOME] + os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
DESKTOPS = [d.lower() for d in os.environ.get("XDG_CURRENT_DESKTOP", "").split(":") if d]
USER_LIST = f"{CONFIG_HOME}/mimeapps.list"

CATEGORIES = [
    # (id, grupo, ícono, nombre, descripción, tipos)
    ("browser", "main", "language", "Web browser", "Links and web pages",
     ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"]),
    ("email", "main", "mail", "Email", "mailto: links", ["x-scheme-handler/mailto"]),
    ("files", "main", "folder", "File manager", "Folders, \"Show in folder\"", ["inode/directory"]),
    ("terminal", "main", "terminal", "Terminal", "Commands the shell runs in a terminal (launcher, update logs)", []),
    ("text", "main", "edit_note", "Text editor", "Plain text, logs, config files",
     ["text/plain", "text/x-log", "application/x-shellscript", "text/x-shellscript"]),
    ("images", "media", "image", "Images", "PNG, JPEG, WebP, AVIF, SVG…",
     ["image/png", "image/jpeg", "image/webp", "image/avif", "image/bmp", "image/svg+xml", "image/heic", "image/tiff"]),
    ("gifs", "media", "gif", "GIFs", "Animated images, kept apart so a viewer can play them", ["image/gif", "image/apng"]),
    ("videos", "media", "movie", "Videos", "MP4, MKV, WebM, MOV…",
     ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo", "video/mpeg"]),
    ("music", "media", "music_note", "Music", "MP3, FLAC, OGG, M4A…",
     ["audio/mpeg", "audio/flac", "audio/ogg", "audio/mp4", "audio/x-wav", "audio/x-opus+ogg"]),
    ("pdf", "media", "picture_as_pdf", "PDF", "Documents and e-books", ["application/pdf", "application/epub+zip", "application/vnd.comicbook+zip"]),
    ("archives", "media", "folder_zip", "Archives", "ZIP, 7z, RAR, tar.gz…",
     ["application/zip", "application/x-7z-compressed", "application/vnd.rar", "application/x-compressed-tar", "application/x-tar"]),
    ("office", "media", "description", "Office documents", "Word, Excel, PowerPoint, ODF",
     ["application/msword", "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
      "application/vnd.ms-excel", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
      "application/vnd.openxmlformats-officedocument.presentationml.presentation",
      "application/vnd.oasis.opendocument.text", "application/vnd.oasis.opendocument.spreadsheet",
      "application/vnd.oasis.opendocument.presentation"]),
    ("calendar", "media", "calendar_month", "Calendar files", ".ics invitations", ["text/calendar"]),
]


def ini(path):
    p = configparser.ConfigParser(interpolation=None, strict=False, delimiters=("=",))
    p.optionxform = str
    try:
        p.read(path, encoding="utf-8")
    except (configparser.Error, UnicodeDecodeError):
        pass
    return p


# ---------- apps instaladas ----------
def load_apps():
    """id → {name, icon, exec, mimes, terminal, hidden}. El primero en XDG_DATA_DIRS gana (como el menú)."""
    apps = {}
    for base in DATA_DIRS:
        root = f"{base}/applications"
        if not os.path.isdir(root):
            continue
        for dirpath, _, files in os.walk(root):
            for f in files:
                if not f.endswith(".desktop"):
                    continue
                path = os.path.join(dirpath, f)
                app_id = os.path.relpath(path, root).replace("/", "-")
                if app_id in apps:
                    continue
                e = ini(path)
                if not e.has_section("Desktop Entry"):
                    continue
                d = e["Desktop Entry"]
                if d.get("Type", "Application") != "Application" or d.get("Hidden", "false") == "true":
                    apps[app_id] = None          # oculta: tapa a las de más abajo pero no se lista
                    continue
                apps[app_id] = {
                    "id": app_id,
                    "name": d.get("Name", app_id[:-8]),
                    "icon": d.get("Icon", ""),
                    "exec": (d.get("Exec", "").split() or [""])[0],
                    "mimes": [m for m in d.get("MimeType", "").split(";") if m],
                    "terminalEmulator": "TerminalEmulator" in d.get("Categories", ""),
                    "noDisplay": d.get("NoDisplay", "false") == "true",
                }
    return {k: v for k, v in apps.items() if v}


# ---------- resolución ----------
def mimeapps_files():
    files = []
    for base in [CONFIG_HOME] + CONFIG_DIRS:
        files += [f"{base}/{d}-mimeapps.list" for d in DESKTOPS] + [f"{base}/mimeapps.list"]
    for base in DATA_DIRS:
        files += [f"{base}/applications/{d}-mimeapps.list" for d in DESKTOPS] + [f"{base}/applications/mimeapps.list"]
    return [f for f in files if os.path.isfile(f)]


def load_defaults():
    """mime → lista de ids, en orden de prioridad (todas las mimeapps.list y luego mimeinfo.cache)."""
    chain = {}
    for f in mimeapps_files():
        p = ini(f)
        if p.has_section("Default Applications"):
            for mime, ids in p["Default Applications"].items():
                chain.setdefault(mime, []).extend(i for i in ids.split(";") if i)
    for base in DATA_DIRS:
        p = ini(f"{base}/applications/mimeinfo.cache")
        if p.has_section("MIME Cache"):
            for mime, ids in p["MIME Cache"].items():
                chain.setdefault(mime, []).extend(i for i in ids.split(";") if i)
    return chain


def resolve(mime, chain, apps):
    return next((i for i in chain.get(mime, []) if i in apps), "")


def user_defaults():
    p = ini(USER_LIST)
    return dict(p["Default Applications"]) if p.has_section("Default Applications") else {}


# ---------- base de datos MIME ----------
def load_globs():
    """mime → extensiones ('.md') y patrón → mime."""
    exts, by_pattern = {}, {}
    for base in reversed(DATA_DIRS):
        path = f"{base}/mime/globs2"
        try:
            lines = open(path, encoding="utf-8").read().splitlines()
        except OSError:
            continue
        for line in lines:
            if line.startswith("#"):
                continue
            parts = line.split(":")
            if len(parts) < 3:
                continue
            mime, pattern = parts[1], parts[2]
            if pattern.startswith("*.") and not any(c in pattern[2:] for c in "*?["):
                ext = pattern[1:].lower()
                exts.setdefault(mime, [])
                if ext not in exts[mime]:
                    exts[mime].append(ext)
                by_pattern.setdefault(ext, mime)
    return exts, by_pattern


def comment(mime):
    for base in DATA_DIRS:
        try:
            text = open(f"{base}/mime/{mime}.xml", encoding="utf-8").read()
        except OSError:
            continue
        m = re.search(r"<comment>([^<]+)</comment>", text)
        if m:
            return m.group(1)
    if mime.startswith("x-scheme-handler/"):
        return f"Opens {mime.split('/')[1]}:// links (from the browser or other apps)"
    return ""


def all_mimes(apps, chain):
    known = set(chain)
    for a in apps.values():
        known.update(a["mimes"])
    return known


def candidates(mimes, apps, current):
    """Apps que declaran alguno de los tipos, las que cubren más primero; la actual siempre incluida."""
    score = {}
    for a in apps.values():
        n = sum(1 for m in mimes if m in a["mimes"])
        if n and not a["noDisplay"]:      # los lanzadores ocultos (p. ej. "kitty URL Launcher") solo si ya son los actuales
            score[a["id"]] = n
    out, names = [], set()
    for c in current:
        if c and c not in out:
            out.append(c)
            names.add(apps[c]["name"])
    for i in sorted(score, key=lambda i: (-score[i], apps[i]["name"].lower())):
        if i not in out and apps[i]["name"] not in names:   # mismo nombre con dos .desktop: solo uno
            out.append(i)
            names.add(apps[i]["name"])
    return out[:8]


def category_of(mime):
    return next((c[3] for c in CATEGORIES if mime in c[5]), "")


def type_row(mime, chain, apps, exts):
    default = resolve(mime, chain, apps)
    wanted = (chain.get(mime) or [""])[0]
    return {
        "mime": mime,
        "ext": (exts.get(mime) or [""])[0] if not mime.startswith("x-scheme-handler/") else mime.split("/")[1] + "://",
        "comment": comment(mime),
        "category": category_of(mime),
        "default": default,
        "missing": wanted if wanted and wanted not in apps else "",     # lo pedido en mimeapps.list ya no está instalado
        "candidates": candidates([mime], apps, [default]),
    }


def app_brief(a):
    return {"id": a["id"], "name": a["name"], "icon": a["icon"], "exec": a["exec"]}


def state():
    apps = load_apps()
    chain = load_defaults()
    exts, _ = load_globs()
    cats = []
    for cid, group, icon, name, desc, mimes in CATEGORIES:
        if cid == "terminal":
            cands, seen = [], set()
            for a in sorted(apps.values(), key=lambda a: a["name"].lower()):
                if a["terminalEmulator"] and not a["noDisplay"] and a["exec"] not in seen:
                    seen.add(a["exec"])
                    cands.append(a["id"])
            cats.append({"id": cid, "group": group, "icon": icon, "name": name, "description": desc, "mimes": [], "candidates": cands})
            continue
        rows = [{"mime": m, "ext": (exts.get(m) or [""])[0], "default": resolve(m, chain, apps)} for m in mimes]
        cats.append({"id": cid, "group": group, "icon": icon, "name": name, "description": desc, "mimes": rows,
                     "candidates": candidates(mimes, apps, [r["default"] for r in rows])})
    covered = {m for c in CATEGORIES for m in c[5]}
    overrides = [type_row(m, chain, apps, exts) for m in sorted(user_defaults()) if m not in covered]
    listed = {i for c in cats for i in c["candidates"]} | {o["default"] for o in overrides} | {i for o in overrides for i in o["candidates"]}
    return {
        "categories": cats,
        "overrides": overrides,
        "apps": {i: app_brief(a) for i, a in apps.items() if i in listed or not a["noDisplay"]},
    }


def lookup(query):
    q = query.strip().lower()
    if not q:
        return []
    apps = load_apps()
    chain = load_defaults()
    exts, by_pattern = load_globs()
    found = []
    ext = q if q.startswith(".") else "." + q.rstrip(":")
    if ext in by_pattern:
        found.append(by_pattern[ext])
    scheme = "x-scheme-handler/" + q.rstrip(":")
    if q.endswith(":") or scheme in chain:
        found.append(scheme)
    for mime in sorted(all_mimes(apps, chain) | set(exts)):
        if len(found) >= 8:
            break
        if mime not in found and (q in mime or any(e.startswith(ext) for e in exts.get(mime, []))):
            found.append(mime)
    return [type_row(m, chain, apps, exts) for m in found[:8]]


def set_default(app_id, mimes):
    if not re.fullmatch(r"[\w.+-]+\.desktop", app_id) or not mimes:
        sys.exit("usage: default_apps.py set APP.desktop MIME...")
    for m in mimes:
        if not re.fullmatch(r"[\w.+-]+/[\w.+-]+", m):
            sys.exit(f"invalid MIME type: {m}")
    subprocess.run(["xdg-mime", "default", app_id, *mimes], check=True)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "state"
    if cmd == "state":
        print(json.dumps(state()))
    elif cmd == "lookup":
        print(json.dumps(lookup(" ".join(sys.argv[2:]))))
    elif cmd == "set" and len(sys.argv) > 3:
        set_default(sys.argv[2], sys.argv[3:])
    else:
        sys.exit(__doc__)
