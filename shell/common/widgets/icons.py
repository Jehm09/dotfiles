#!/usr/bin/env python3
"""Genera icons.js: los íconos de Material Symbols Rounded que usa el shell, como paths SVG en una caja de
960 × 960 (sin relleno: peso 400; relleno: peso 500; opsz 20, como Icon.qml), para dibujarlos con Shape. Como
texto, la fuente variable rellena muestra costuras donde se superponen sus contornos, pierde el relleno con
QtRendering y se ve pálida dentro de capas. Busca los nombres en el código (literales y prefijos como
`wifi_${n}_bar`): al usar un ícono nuevo, volver a correrlo; mientras tanto ese ícono sale como texto.
Uso: python3 -I icons.py [MaterialSymbolsRounded.ttf]"""
import json
import pathlib
import re
import sys

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

FONT = "/usr/share/fonts/ttf-material-symbols-variable/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf"
SHELL = pathlib.Path(__file__).resolve().parents[2]

font = TTFont(sys.argv[1] if len(sys.argv) > 1 else FONT)
cmap = {v: k for k, v in font.getBestCmap().items()}
ligatures = {}
for lookup in font["GSUB"].table.LookupList.Lookup:
    for sub in lookup.SubTable:
        sub = sub.ExtSubTable if lookup.LookupType == 7 else sub
        for first, ligs in getattr(sub, "ligatures", {}).items():
            for lig in ligs:
                name = chr(cmap.get(first, 63)) + "".join(chr(cmap.get(c, 63)) for c in lig.Component)
                ligatures[name] = lig.LigGlyph

# Nombres usados: literales "nombre" y prefijos de plantillas (`battery_${x}` → todos los battery_*)
code = "\n".join(p.read_text() for ext in ("*.qml", "*.js") for p in SHELL.rglob(ext) if p.name != "icons.js")
names = {n for n in re.findall(r'"([a-z][a-z0-9_]{1,40})"', code) if n in ligatures}
for prefix in re.findall(r'[`"]([a-z][a-z0-9_]*_)\$\{', code):
    names |= {n for n in ligatures if n.startswith(prefix)}

outline = font.getGlyphSet(location={"FILL": 0, "wght": 400, "opsz": 20, "GRAD": 0})
filled = font.getGlyphSet(location={"FILL": 1, "wght": 500, "opsz": 20, "GRAD": 0})


def path(glyphs, glyph):
    pen = SVGPathPen(glyphs, ntos=lambda v: str(round(v)))          # 1/960 de ícono: de sobra
    glyphs[glyph].draw(TransformPen(pen, (1, 0, 0, -1, 0, 960)))       # y hacia abajo, como en QML
    return pen.getCommands()


table = {}
for name in sorted(names):
    glyph = ligatures[name]
    fill_glyph = glyph + ".fill" if glyph + ".fill" in filled else glyph
    table[name] = [path(outline, glyph), path(filled, fill_glyph)]

out = pathlib.Path(__file__).with_name("icons.js")
out.write_text(".pragma library\n// Generado por icons.py (no editar a mano). nombre → [sin relleno, relleno]\nvar glyphs = "
               + json.dumps(table, separators=(",", ":")) + ";\n")
print(out.name, len(table), "icons,", out.stat().st_size // 1024, "KB")
