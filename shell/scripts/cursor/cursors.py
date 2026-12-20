#!/usr/bin/env python3
"""Cursor del mouse (Settings → Appearance → Cursor, mockup 20).

  cursors.py list               temas instalados (JSON) agrupados por familia (primera palabra del nombre:
                                Bibata-Modern-Amber → Bibata · "Modern Amber"); por variante: su versión zurda
                                (-Right / -left, `mirror`) y vistas previas en png (flecha, mano, texto, espera) en ~/.cache/shell/cursors
  cursors.py apply TEMA TAMAÑO  lo aplica ya (Hyprland, gsettings) y lo deja en ~/.local/state/shell/hypr-cursor.lua,
                                que hypr/config/env.lua carga al arrancar (XCURSOR_THEME/SIZE de las apps nuevas)
"""
import json, os, re, struct, subprocess, sys, zlib

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", HOME + "/.cache"), "shell", "cursors")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME", HOME + "/.local/state"), "shell")
KINDS = (("arrow", ("left_ptr", "default", "arrow")), ("hand", ("pointer", "hand2", "pointing_hand")),
         ("text", ("text", "xterm", "ibeam")), ("wait", ("watch", "wait", "left_ptr_watch")))


def icon_dirs():
    data = os.environ.get("XDG_DATA_HOME", HOME + "/.local/share")
    dirs = [HOME + "/.icons", data + "/icons"]
    dirs += [d + "/icons" for d in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if d]
    return dirs


def themes():
    found = {}
    for base in icon_dirs():
        if not os.path.isdir(base):
            continue
        for name in sorted(os.listdir(base)):
            if name != "default" and name not in found and os.path.isdir(os.path.join(base, name, "cursors")):
                found[name] = os.path.join(base, name, "cursors")
    return found


def xcursor_image(path, want=48):
    """Imagen del tamaño más cercano a `want` de un archivo Xcursor: (ancho, alto, bytes RGBA)."""
    d = open(path, "rb").read()
    if d[:4] != b"Xcur":
        return None
    count = struct.unpack("<I", d[12:16])[0]
    toc = [struct.unpack("<III", d[16 + i * 12:28 + i * 12]) for i in range(count)]
    images = [(size, pos) for kind, size, pos in toc if kind == 0xFFFD0002]
    if not images:
        return None
    size = min({s for s, _ in images}, key=lambda s: abs(s - want))
    pos = next(p for s, p in images if s == size)
    w, h = struct.unpack("<II", d[pos + 16:pos + 24])
    px = d[pos + 36:pos + 36 + w * h * 4]
    out = bytearray(w * h * 4)
    for i in range(0, len(px), 4):
        b, g, r, a = px[i:i + 4]   # ARGB premultiplicado, little endian
        if a:
            out[i:i + 4] = bytes((min(255, r * 255 // a), min(255, g * 255 // a), min(255, b * 255 // a), a))
    return w, h, bytes(out)


def write_png(path, w, h, rgba):
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    raw = b"".join(b"\x00" + rgba[y * w * 4:(y + 1) * w * 4] for y in range(h))
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) \
        + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    tmp = path + ".tmp"
    open(tmp, "wb").write(png)
    os.replace(tmp, path)


def previews(name, cursors):
    paths = []
    for kind, names in KINDS:
        out = os.path.join(CACHE, f"{name}-{kind}.png")
        if not os.path.exists(out):
            for n in names:
                src = os.path.join(cursors, n)
                img = os.path.exists(src) and xcursor_image(os.path.realpath(src))
                if img:
                    write_png(out, *img)
                    break
        paths.append(out if os.path.exists(out) else "")
    return paths


def words(name):
    """Palabras del nombre sin relleno ("cursors", "Linux"): capitaine-cursors-light → [capitaine, light]."""
    return [w for w in re.split(r"[-_ ]+", name) if w and w.lower() not in ("cursor", "cursors", "linux")]


def nice(word):
    # RosePineDawn → Rose Pine Dawn (solo en variantes: el nombre de la familia queda como lo escribe su autor)
    word = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", word)
    return word[:1].upper() + word[1:]


def mirror_of(name, found):
    """Versión zurda (espejada) de otro tema: Bibata-…-Right, phinger-…-left."""
    m = re.fullmatch(r"(.+)[-_](right|left)", name, flags=re.I)
    return m.group(1) if m and m.group(1) in found else None


def cmd_list():
    os.makedirs(CACHE, exist_ok=True)
    found = themes()
    families = {}
    mirrors = {mirror_of(n, found): n for n in found if mirror_of(n, found)}
    for n, c in found.items():
        if mirror_of(n, found):
            continue
        w = words(n) or [n]
        families.setdefault(w[0].lower(), []).append({
            "name": n, "label": " ".join(nice(x) for x in w[1:]) or "Default", "first": w[0],
            "full": " ".join([w[0][:1].upper() + w[0][1:]] + [nice(x) for x in w[1:]]),
            "mirror": mirrors.get(n, ""), "previews": previews(n, c)})
    out = []
    for variants in families.values():
        variants.sort(key=lambda v: (v["label"] != "Default", v["label"].lower()))
        # Un tema solo lleva su nombre completo; una familia, la palabra común
        first = variants[0]["first"]
        name = variants[0]["full"] if len(variants) == 1 else first[:1].upper() + first[1:]
        out.append({"family": name, "variants": variants})
    # Bibata primero (la de siempre), después por nombre
    out.sort(key=lambda f: (f["family"] != "Bibata", f["family"].lower()))
    print(json.dumps(out))


def cmd_apply(theme, size):
    if theme not in themes() or not re.fullmatch(r"[\w.+-]+", theme):
        sys.exit(f"cursor theme not found: {theme}")
    size = max(16, min(96, int(size)))
    lua = f'CURSOR_THEME = "{theme}"\nCURSOR_SIZE = {size}\n'
    os.makedirs(STATE, exist_ok=True)
    tmp = os.path.join(STATE, "hypr-cursor.lua.tmp")
    open(tmp, "w").write("-- Generado por Settings → Appearance → Cursor. No editar a mano.\n" + lua)
    os.replace(tmp, os.path.join(STATE, "hypr-cursor.lua"))
    run = lambda *c: subprocess.run(c, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # Las apps que lance Hyprland desde ahora heredan las variables; las que ya están abiertas siguen con el anterior
    run("hyprctl", "eval", lua.replace("\n", "; ") + f'hl.env("XCURSOR_THEME", "{theme}"); hl.env("XCURSOR_SIZE", "{size}")')
    run("hyprctl", "setcursor", theme, str(size))
    run("gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", theme)
    run("gsettings", "set", "org.gnome.desktop.interface", "cursor-size", str(size))


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["list"]:
        cmd_list()
    elif args[:1] == ["apply"] and len(args) == 3:
        cmd_apply(args[1], args[2])
    else:
        sys.exit("usage: cursors.py list | apply THEME SIZE")
