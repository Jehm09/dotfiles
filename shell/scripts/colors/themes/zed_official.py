#!/usr/bin/env python3
"""Zed with a fixed rice theme that has an official Zed version (Catppuccin, Tokyo Night…).

matugen generates ~/.config/zed/themes/material-you.json from the theme palette, but syntax highlighting comes
from the ANSI colors, which aren't the editor's (in Tokyo Night the terminal "green" is turquoise, and
keywords ended up blue instead of purple). If the official extension is installed, this script copies its style
as-is into the matching "Material You Dark/Light" variant; otherwise the generated one stays. Not called with a
wallpaper (no fixed theme).

  zed_official.py --dark ID --light ID      themes.json ids
"""
import argparse
import glob
import json
import os

HOME = os.path.expanduser("~")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
DATA = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local", "share")
ZED_THEME = os.path.join(CONFIG, "zed", "themes", "material-you.json")
EXTENSIONS = os.path.join(DATA, "zed", "extensions", "installed")

# rice id -> official Zed theme name (from its extension: tokyo-night, tokyo-night-dark, catppuccin).
OFFICIAL = {
    "tokyonight-night": "Tokyo Night",
    "tokyonight-storm": "Tokyo Night Storm",
    "tokyonight-moon": "Tokyo Night Moon",
    "tokyonight-day": "Tokyo Night Light",
    "tokyonight-dark": "Tokyo Night Dark",
    "catppuccin-latte": "Catppuccin Latte",
    "catppuccin-frappe": "Catppuccin Frappé",
    "catppuccin-macchiato": "Catppuccin Macchiato",
    "catppuccin-mocha": "Catppuccin Mocha",
}


# Our variants of an official theme: rice id -> (official theme, color swaps). The accent goes from blue to purple, and what
# was already purple (keywords) to the darker one so it still stands apart from functions.
VARIANTS = {
    "tokyonight-dark-purple": ("Tokyo Night Dark", {"#7aa2f7": "#bb9af7", "#bb9af7": "#9d7cd8", "#3d59a1": "#6b4fa0"}),
}


def recolor(value, swaps):
    """Swaps colors at any depth, keeping their alpha. The terminal palette stays: its blue has to be blue."""
    if isinstance(value, dict):
        return {k: v if k.startswith("terminal.") else recolor(v, swaps) for k, v in value.items()}
    if isinstance(value, list):
        return [recolor(v, swaps) for v in value]
    if isinstance(value, str) and value[:7].lower() in swaps:
        return swaps[value[:7].lower()] + value[7:]
    return value


def official_style(theme_id, official):
    name, swaps = VARIANTS.get(theme_id) or (OFFICIAL.get(theme_id), {})
    theme = official.get(name)
    return recolor(theme["style"], swaps) if theme else None


def installed_themes():
    themes = {}
    for path in glob.glob(os.path.join(EXTENSIONS, "*", "themes", "*.json")):
        try:
            with open(path) as f:
                for theme in json.load(f).get("themes", []):
                    themes.setdefault(theme.get("name"), theme)
        except (OSError, ValueError):
            continue
    return themes


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dark", default="")
    parser.add_argument("--light", default="")
    args = parser.parse_args()

    try:
        with open(ZED_THEME) as f:
            doc = json.load(f)
    except (OSError, ValueError):
        return
    official = installed_themes()
    wanted = {"dark": args.dark, "light": args.light}
    changed = False
    for variant in doc.get("themes", []):
        style = official_style(wanted.get(variant.get("appearance")), official)
        if style:
            variant["style"] = style
            changed = True
    if changed:
        tmp = ZED_THEME + ".tmp"
        with open(tmp, "w") as f:
            json.dump(doc, f, indent=2)
        os.replace(tmp, ZED_THEME)   # all at once: Zed reloads the file when it changes


if __name__ == "__main__":
    main()
