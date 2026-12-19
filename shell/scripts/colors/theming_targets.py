#!/usr/bin/env python3
"""Archivos a los que el cambio de colores (fondo o tema) les escribe la paleta, para Settings → Themes.

Lee las plantillas de shell/matugen/config.toml (así una plantilla nueva aparece sola) y suma los
destinos que escriben los scripts aparte de matugen: kitty (applycolor.sh), Qt/KDE (kdeglobals) y
VS Code y sus forks (material-code-set-color.sh). Salida: JSON con nombre, ícono, ruta y última escritura.
"""
import json
import os
import tomllib

HOME = os.path.expanduser("~")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
STATE = os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local", "state")
MATUGEN_CONFIG = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "matugen", "config.toml")

# Plantilla de matugen -> (nombre, ícono). None = archivo interno del pipeline, no se muestra.
MATUGEN_NAMES = {
    "m3colors": ("Shell (bar, panels)", "widgets"),
    "hyprland": ("Hyprland borders", "select_window"),
    "hyprlock": ("Lock screen", "lock"),
    "fuzzel": ("Fuzzel launcher", "search"),
    "gtk3": ("GTK 3 apps", "web_asset"),
    "gtk4": ("GTK 4 apps", "web_asset"),
    "zed": ("Zed editor", "code"),
    "kde": None,        # se muestra aparte, como kdeglobals
    "vscode": None,
    "kde_colors": None,
    "wallpaper": None,
}
EDITORS = [
    ("Code", "VS Code"), ("VSCodium", "VSCodium"), ("Code - OSS", "Code - OSS"), ("Cursor", "Cursor"),
    ("Code - Insiders", "VS Code Insiders"), ("Windsurf", "Windsurf"), ("Antigravity", "Antigravity"),
]


def target(name, icon, path, engine):
    path = os.path.expanduser(path)
    try:
        mtime = int(os.path.getmtime(path) * 1000)
    except OSError:
        mtime = 0
    return {"name": name, "icon": icon, "path": path, "file": os.path.basename(path),
            "exists": mtime > 0, "modified": mtime, "engine": engine}


def main():
    targets = []
    try:
        with open(MATUGEN_CONFIG, "rb") as f:
            templates = tomllib.load(f).get("templates", {})
    except (OSError, tomllib.TOMLDecodeError):
        templates = {}
    for key, tpl in templates.items():
        if "output_path" not in tpl:
            continue
        info = MATUGEN_NAMES.get(key, (key.replace("_", " ").capitalize(), "description"))
        if info is None:
            continue
        targets.append(target(info[0], info[1], tpl["output_path"], "matugen"))
    targets.append(target("Kitty terminal", "terminal", os.path.join(STATE, "quickshell/user/generated/terminal/kitty-theme.conf"), "script"))
    targets.append(target("Qt / KDE apps (Dolphin)", "folder_open", os.path.join(CONFIG, "kdeglobals"), "script"))
    for folder, label in EDITORS:
        path = os.path.join(CONFIG, folder, "User", "settings.json")
        if os.path.isfile(path):
            # material-code-set-color.sh solo corre con los colores del fondo (no con un tema fijo).
            targets.append(target(label, "code", path, "wallpaper-only"))
    print(json.dumps({"targets": targets}))


if __name__ == "__main__":
    main()
