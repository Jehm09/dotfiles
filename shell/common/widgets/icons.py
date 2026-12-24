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

from fontTools.pens.basePen import BasePen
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


class PathPen(BasePen):
    """Solo M/L/Q/Z con enteros (1/960 de ícono: de sobra): el mismo glifo en dos puntos del eje FILL da la misma
    secuencia de comandos, así Icon.qml puede interpolar los números (SVGPathPen mezcla H/V según la forma)."""
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.out = []

    def _moveTo(self, p):
        self.out.append("M%d %d" % (round(p[0]), round(p[1])))

    def _lineTo(self, p):
        self.out.append("L%d %d" % (round(p[0]), round(p[1])))

    def _qCurveToOne(self, p1, p2):
        self.out.append("Q%d %d %d %d" % (round(p1[0]), round(p1[1]), round(p2[0]), round(p2[1])))

    def _curveToOne(self, p1, p2, p3):
        self.out.append("C%d %d %d %d %d %d" % (*map(round, (*p1, *p2, *p3)),))

    def _closePath(self):
        self.out.append("Z")


def path(glyphs, glyph):
    pen = PathPen(glyphs)
    glyphs[glyph].draw(TransformPen(pen, (1, 0, 0, -1, 0, 960)))       # y hacia abajo, como en QML
    return "".join(pen.out)


# Con FILL ≥ 0,99 la fuente cambia al glifo .fill (otra forma, no interpolable): para animar el relleno como la
# fuente variable, el 3.º path es el glifo base casi relleno; si no hay .fill, sirve el relleno mismo
almost = font.getGlyphSet(location={"FILL": 0.98, "wght": 500, "opsz": 20, "GRAD": 0})
table = {}
for name in sorted(names):
    glyph = ligatures[name]
    fill_glyph = glyph + ".fill" if glyph + ".fill" in filled else glyph
    table[name] = [path(outline, glyph), path(filled, fill_glyph)]
    if fill_glyph != glyph:
        table[name].append(path(almost, glyph))

out = pathlib.Path(__file__).with_name("icons.js")
out.write_text(".pragma library\n// Generado por icons.py (no editar a mano). nombre → [sin relleno, relleno, base casi relleno (si difiere)]\nvar glyphs = "
               + json.dumps(table, separators=(",", ":")) + ";\n")
print(out.name, len(table), "icons,", out.stat().st_size // 1024, "KB")
