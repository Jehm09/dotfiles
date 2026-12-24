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
    wanted = {"dark": OFFICIAL.get(args.dark), "light": OFFICIAL.get(args.light)}
    changed = False
    for variant in doc.get("themes", []):
        source = official.get(wanted.get(variant.get("appearance")))
        if source:
            variant["style"] = source["style"]
            changed = True
    if changed:
        tmp = ZED_THEME + ".tmp"
        with open(tmp, "w") as f:
            json.dump(doc, f, indent=2)
        os.replace(tmp, ZED_THEME)   # all at once: Zed reloads the file when it changes


if __name__ == "__main__":
    main()
