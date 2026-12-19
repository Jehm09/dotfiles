#!/usr/bin/env python3
"""Convierte el tema oscuro y el claro elegidos de themes.json en lo mismo que genera matugen desde el fondo:

  --matugen  JSON para `matugen json` (renderiza las plantillas: shell, Hyprland, GTK, fuzzel...)
  --scss     material_colors.scss (lo lee applycolor.sh para kitty: tokens + term0..15)
  --kde-dir  ThemePreset.colors / ThemePresetAlt.colors (esquema KDE exacto para Dolphin y Qt)

Los tokens Material 3 se derivan de la paleta (fondos, superficies, acentos) para que el shell
use los colores reales del tema en vez de una paleta generada a partir de una semilla.
Solo stdlib: corre sin el venv de quickshell.
"""
import argparse
import json
import os
import sys

THEMES_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "themes.json")


def to_rgb(hex_color):
    h = hex_color.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def to_hex(rgb):
    return "#" + "".join(f"{max(0, min(255, round(c))):02x}" for c in rgb)


def mix(a, b, t):
    """t = peso de b (0 = a, 1 = b)."""
    ra, rb = to_rgb(a), to_rgb(b)
    return to_hex(tuple(x + (y - x) * t for x, y in zip(ra, rb)))


def resolve(dark_id, light_id):
    with open(THEMES_FILE) as f:
        data = json.load(f)
    by_id = {t["id"]: t for t in data["themes"]}

    def pick(theme_id, mode, default_id):
        t = by_id.get(theme_id) or by_id.get(default_id)
        if t is None or t["mode"] != mode:
            t = next(t for t in data["themes"] if t["mode"] == mode)
        return t

    return pick(dark_id, "dark", data["defaultDark"]), pick(light_id, "light", data["defaultLight"])


def tokens(v):
    """Tokens Material 3 (los 50 que exporta matugen) a partir de la paleta de una variante."""
    dark = v["mode"] == "dark"
    bg, fg = v["bg"], v["fg"]
    bg_dim = v["bgDim"]
    bg_deep = v.get("bgDeep") or mix(bg_dim, "#000000" if dark else fg, 0.12 if dark else 0.06)
    s0, s1, s2 = v["surface0"], v["surface1"], v["surface2"]
    t = {
        "background": bg, "on_background": fg,
        "surface": bg, "on_surface": fg,
        "surface_variant": s1 if dark else s0, "on_surface_variant": v["fgDim"],
        "outline": v["muted"], "outline_variant": s2 if dark else s1,
        "inverse_surface": fg, "inverse_on_surface": bg,
        "shadow": "#000000", "scrim": "#000000",
        "surface_tint": v["primary"], "source_color": v["primary"],
    }
    if dark:
        # Oscuro: los contenedores suben de nivel aclarándose (como en Material 3).
        t.update({
            "surface_dim": bg_dim, "surface_bright": s1,
            "surface_container_lowest": bg_deep, "surface_container_low": bg_dim,
            "surface_container": mix(bg, s0, 0.5), "surface_container_high": s0,
            "surface_container_highest": s1,
            "inverse_primary": mix(v["primary"], bg, 0.45),
        })
    else:
        # Claro: los contenedores suben de nivel oscureciéndose.
        t.update({
            "surface_dim": bg_deep, "surface_bright": mix(bg, "#ffffff", 0.5),
            "surface_container_lowest": mix(bg, "#ffffff", 0.6), "surface_container_low": bg,
            "surface_container": bg_dim, "surface_container_high": bg_deep,
            "surface_container_highest": s0,
            "inverse_primary": mix(v["primary"], "#ffffff", 0.45),
        })
    for role in ("primary", "secondary", "tertiary", "error"):
        c = v[role]
        if dark:
            t.update({
                role: c, f"on_{role}": bg_deep,
                f"{role}_container": mix(bg, c, 0.30), f"on_{role}_container": mix(c, fg, 0.5),
                f"{role}_fixed": mix(c, "#ffffff", 0.55), f"{role}_fixed_dim": c,
                f"on_{role}_fixed": bg_deep, f"on_{role}_fixed_variant": mix(bg_deep, c, 0.35),
            })
        else:
            t.update({
                role: c, f"on_{role}": mix(bg, "#ffffff", 0.6),
                f"{role}_container": mix(bg, c, 0.22), f"on_{role}_container": mix(c, fg, 0.45),
                f"{role}_fixed": mix(bg, c, 0.22), f"{role}_fixed_dim": mix(bg, c, 0.4),
                f"on_{role}_fixed": mix(c, fg, 0.6), f"on_{role}_fixed_variant": c,
            })
    # matugen no exporta fixed para error: se quitan para no meter claves que no existen.
    for k in ("error_fixed", "error_fixed_dim", "on_error_fixed", "on_error_fixed_variant"):
        t.pop(k, None)
    return t


def matugen_json(dark, light, mode, image=""):
    td, tl = tokens(dark), tokens(light)
    current = td if mode == "dark" else tl
    colors = {k: {"dark": {"color": td[k]}, "light": {"color": tl[k]}, "default": {"color": current[k]}}
              for k in td}
    # Los custom_colors de matugen/config.toml (rojo, verde…; los usa la plantilla de Zed): con un tema fijo
    # salen de sus colores ANSI (term1..6), así Catppuccin conserva su propio rojo, verde, etc.
    for i, hue in enumerate(("red", "green", "yellow", "blue", "magenta", "cyan"), start=1):
        colors[hue] = {"dark": {"color": dark["term"][i]}, "light": {"color": light["term"][i]},
                       "default": {"color": (dark if mode == "dark" else light)["term"][i]}}
    # image: lo usan las plantillas wallpaper.txt y kde/color.txt; sin él matugen corta con ResolveError.
    return {"colors": colors, "mode": mode, "is_dark_mode": mode == "dark", "image": image}


def camel(key):
    head, *rest = key.split("_")
    return head + "".join(p.capitalize() for p in rest)


def scss(variant, term_variant):
    """material_colors.scss con los nombres que espera applycolor.sh (camelCase + term0..15)."""
    t = tokens(variant)
    lines = [f"$darkmode: {'True' if variant['mode'] == 'dark' else 'False'};", "$transparent: False;"]
    lines += [f"${role}_paletteKeyColor: {variant[src].upper()};" for role, src in (
        ("primary", "primary"), ("secondary", "secondary"), ("tertiary", "tertiary"),
        ("neutral", "muted"), ("neutral_variant", "fgDim"))]
    lines += [f"${camel(k)}: {v.upper()};" for k, v in t.items() if k != "source_color"]
    success = variant["success"]
    lines += [
        f"$success: {success.upper()};",
        f"$onSuccess: {t['on_primary'].upper()};",
        f"$successContainer: {mix(variant['bg'], success, 0.3).upper()};",
        f"$onSuccessContainer: {mix(success, variant['fg'], 0.5).upper()};",
    ]
    lines += [f"$term{i}: {c.upper()};" for i, c in enumerate(term_variant["term"])]
    # Fondo y texto de la terminal aparte: el color0 de un tema es su "negro" ANSI, no el fondo.
    lines += [f"$termBg: {term_variant['bg'].upper()};", f"$termFg: {term_variant['fg'].upper()};"]
    return "\n".join(lines) + "\n"


def kde_scheme(v, scheme_id, display_name):
    """Esquema de color KDE con los colores exactos del tema (Dolphin, diálogos, kcm, pavucontrol-qt)."""
    t = tokens(v)
    fg, bg = v["fg"], v["bg"]
    fore = {
        "ForegroundNormal": fg, "ForegroundInactive": v["muted"], "ForegroundActive": v["primary"],
        "ForegroundLink": v["link"], "ForegroundVisited": v["visited"],
        "ForegroundNegative": v["error"], "ForegroundNeutral": v["warning"], "ForegroundPositive": v["success"],
        "DecorationFocus": v["primary"], "DecorationHover": v["primary"],
    }
    groups = {
        "Colors:Button": (v["surface0"], v["surface1"]),
        "Colors:Complementary": (t["surface_container_lowest"], v["bgDim"]),
        "Colors:Header": (v["bgDim"], v["bgDim"]),
        "Colors:Header][Inactive": (v["bgDim"], v["bgDim"]),
        "Colors:Tooltip": (v["bgDim"], v["surface0"]),
        "Colors:View": (bg, mix(bg, v["surface0"], 0.35)),
        "Colors:Window": (v["bgDim"], v["surface0"]),
    }
    out = [
        "[ColorEffects:Disabled]", f"Color={bg}", "ColorAmount=0.5", "ColorEffect=3",
        "ContrastAmount=0", "ContrastEffect=0", "IntensityAmount=0", "IntensityEffect=0", "",
        "[ColorEffects:Inactive]", "ChangeSelectionColor=true", f"Color={bg}", "ColorAmount=0.025",
        "ColorEffect=0", "ContrastAmount=0.1", "ContrastEffect=0", "Enable=true",
        "IntensityAmount=0", "IntensityEffect=0", "",
    ]
    for name, (normal, alternate) in groups.items():
        out.append(f"[{name}]")
        out += [f"BackgroundAlternate={alternate}", f"BackgroundNormal={normal}"]
        out += [f"{k}={val}" for k, val in sorted(fore.items())]
        out.append("")
    sel_fg = t["on_primary"]
    out += ["[Colors:Selection]", f"BackgroundAlternate={v['primary']}", f"BackgroundNormal={v['primary']}",
            f"DecorationFocus={v['primary']}", f"DecorationHover={mix(v['primary'], fg, 0.3)}"]
    out += [f"{k}={sel_fg}" for k in ("ForegroundActive", "ForegroundInactive", "ForegroundLink",
                                      "ForegroundNegative", "ForegroundNeutral", "ForegroundNormal",
                                      "ForegroundPositive", "ForegroundVisited")]
    out += ["", "[General]", f"ColorScheme={scheme_id}", f"Name={display_name}", "shadeSortColumn=true", "",
            "[KDE]", "contrast=4", "",
            "[WM]", f"activeBackground={v['bgDim']}", f"activeBlend={fg}", f"activeForeground={fg}",
            f"inactiveBackground={v['bgDim']}", f"inactiveBlend={v['muted']}", f"inactiveForeground={v['muted']}", ""]
    return "\n".join(out)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--dark", default="", help="id del tema oscuro (themes.json)")
    p.add_argument("--light", default="", help="id del tema claro (themes.json)")
    p.add_argument("--mode", choices=("dark", "light"), required=True)
    p.add_argument("--term-mode", choices=("dark", "light"), help="forzar la paleta de terminal (forceDarkMode)")
    p.add_argument("--matugen")
    p.add_argument("--scss")
    p.add_argument("--kde-dir")
    p.add_argument("--image", default="")
    a = p.parse_args()

    dark, light = resolve(a.dark, a.light)
    current = dark if a.mode == "dark" else light
    term = dark if (a.term_mode or a.mode) == "dark" else light

    if a.matugen:
        with open(a.matugen, "w") as f:
            json.dump(matugen_json(dark, light, a.mode, a.image), f)
    if a.scss:
        with open(a.scss, "w") as f:
            f.write(scss(current, term))
    if a.kde_dir:
        os.makedirs(a.kde_dir, exist_ok=True)
        name = current["name"]
        # Dos nombres: plasma-apply-colorscheme no recarga si el esquema "ya está puesto".
        for scheme_id in ("ThemePreset", "ThemePresetAlt"):
            with open(os.path.join(a.kde_dir, f"{scheme_id}.colors"), "w") as f:
                f.write(kde_scheme(current, scheme_id, name))
    print(f"{current['name']} ({a.mode})")


if __name__ == "__main__":
    sys.exit(main())
