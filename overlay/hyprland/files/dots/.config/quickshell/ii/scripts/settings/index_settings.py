#!/usr/bin/env python3
"""Índice de búsqueda de Settings: lee las páginas (modules/settings/*.qml) y saca cada sección, subsección
y ajuste (interruptores, números, deslizadores) con su página y sección. Así cualquier ajuste nuevo queda
buscable sin mantener una lista a mano. Salida: {"entries": [{page, pageName, pageIcon, section, label,
kind, icon}]}.
"""
import json
import os
import re
import sys

SETTINGS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "settings")
LABELLED = {  # componente -> propiedad con su texto
    "ContentSection": "title",
    "ContentSubsection": "title",
    "ConfigSwitch": "text",
    "ConfigSpinBox": "text",
    "ConfigSlider": "text",
}
ICON_PROPS = ("icon", "buttonIcon")
TR = re.compile(r'Translation\.tr\("((?:[^"\\]|\\.)*)"\)')
STRING = re.compile(r'"(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'|`(?:[^`\\]|\\.)*`')
COMPONENT_START = re.compile(r"\b([A-Z]\w*)\s*\{")
MATERIAL_ICON = re.compile(r"^[a-z0-9_]+$")
# Páginas que muestran otro archivo dentro (p. ej. la pestaña Bluetooth de Network): se indexa como parte de ella.
INCLUDES = {"NetworkConfig": ["BluetoothSettings"]}


def pages():
    """Nombre, ícono y archivo de cada página, del listado de SettingsContent.qml."""
    text = open(os.path.join(SETTINGS_DIR, "SettingsContent.qml")).read()
    out = []
    for block in re.findall(r"\{\s*name:[^{}]*\}", text):
        name = TR.search(block)
        icon = re.search(r'icon:\s*"([^"]+)"', block)
        component = re.search(r'component:\s*"([^"]+)\.qml"', block)
        if name and component:
            out.append((component.group(1), name.group(1), icon.group(1) if icon else "settings"))
    return out


def index_page(path, page, page_name, page_icon):
    entries = []
    stack = []  # [tipo de bloque o None]
    section, subsection = "", ""
    for raw in open(path).read().splitlines():
        line = raw.split("//")[0] if "http" not in raw else raw
        code = STRING.sub('""', line)  # llaves dentro de strings no cuentan
        top = stack[-1] if stack else None
        # Propiedades del bloque actual (texto e ícono del componente que se está leyendo)
        if isinstance(top, dict):
            prop = re.match(r"\s*(\w+)\s*:", line)
            if prop:
                name = prop.group(1)
                # En un texto condicional (estado ? "Cargando…" : "Ajuste") el último es el normal.
                # Texto traducible o literal (p. ej. title: "Wi-Fi").
                found = TR.findall(line) or re.findall(r':\s*"([^"]+)"\s*$', line)
                if name == LABELLED.get(top["type"]) and found:
                    top["label"] = found[-1]
                    if top["type"] == "ContentSection":
                        section, subsection = top["label"], ""
                    elif top["type"] == "ContentSubsection":
                        subsection = top["label"]
                    entries.append(top)
                elif name in ICON_PROPS and (m := re.search(r':\s*"([^"]+)"', line)):
                    top["icon"] = m.group(1) if MATERIAL_ICON.match(m.group(1)) else ""
        # Abre y cierra bloques en orden, para que cada propiedad caiga en su componente
        pos = 0
        for match in re.finditer(r"[{}]", code):
            if match.group() == "{":
                comp = COMPONENT_START.search(code, pos, match.end())
                ctype = comp.group(1) if comp and comp.end() == match.end() else None
                if ctype in LABELLED:
                    kind = {"ContentSection": "section", "ContentSubsection": "subsection"}.get(ctype, "setting")
                    stack.append({"type": ctype, "kind": kind, "page": page, "pageName": page_name,
                                  "pageIcon": page_icon, "section": "" if kind == "section" else section,
                                  "subsection": subsection if kind == "setting" else "", "label": "", "icon": ""})
                else:
                    stack.append(None)
            elif stack:
                closed = stack.pop()
                # Al cerrar una sección o subsección, lo que sigue ya no le pertenece.
                if isinstance(closed, dict) and closed["type"] == "ContentSubsection":
                    subsection = ""
                elif isinstance(closed, dict) and closed["type"] == "ContentSection":
                    section, subsection = "", ""
            pos = match.end()
    for e in entries:  # "Show Docker… (%1)": el número se completa en la página, en el índice no aporta
        e["label"] = re.sub(r"\s*\(%\d\)|\s*%\d", "", e["label"]).strip()
    return [{k: e[k] for k in ("page", "pageName", "pageIcon", "section", "subsection", "label", "kind", "icon")}
            for e in entries if e["label"]]


def main():
    entries = []
    for page, page_name, page_icon in pages():
        path = os.path.join(SETTINGS_DIR, f"{page}.qml")
        if os.path.isfile(path):
            entries.append({"page": page, "pageName": page_name, "pageIcon": page_icon, "section": "",
                            "subsection": "", "label": page_name, "kind": "page", "icon": page_icon})
            entries += index_page(path, page, page_name, page_icon)
            for extra in INCLUDES.get(page, []):
                entries += index_page(os.path.join(SETTINGS_DIR, f"{extra}.qml"), page, page_name, page_icon)
    json.dump({"entries": entries}, sys.stdout)


if __name__ == "__main__":
    main()
