#!/usr/bin/env python3
"""Zed con un tema fijo del rice que tiene versión oficial en Zed (Catppuccin, Tokyo Night…).

matugen genera ~/.config/zed/themes/material-you.json desde la paleta del tema, pero el resaltado de código sale
de los colores ANSI, que no son los del editor (en Tokyo Night el "verde" de la terminal es turquesa, y las
keywords quedaban azules en vez de moradas). Si la extensión oficial está instalada, este script copia su estilo
tal cual en la variante "Material You Dark/Light" correspondiente; si no, queda la generada. Con fondo de pantalla
(sin tema fijo) no se llama.

  zed_official.py --dark ID --light ID      ids de themes.json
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

# id del rice -> nombre del tema oficial de Zed (el de su extensión: tokyo-night, tokyo-night-dark, catppuccin).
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
        os.replace(tmp, ZED_THEME)   # de una vez: Zed recarga el archivo al verlo cambiar


if __name__ == "__main__":
    main()
