#!/usr/bin/env python3
"""Icon theme of the system (Settings → Appearance → Icons).

  icon_themes.py list          installed themes (JSON) grouped by family (Papirus, Papirus-Dark → Papirus): how many of your
                               apps each one draws and a few of them as preview
  icon_themes.py map           writes ~/.cache/shell/app-icons.json, {icon name: file} of every installed app with the current
                               theme: the shell draws those (common/AppIcons.qml)
  icon_themes.py apply THEME   for GTK, Qt/KDE and the shell
  icon_themes.py default       Papirus, only if no theme was ever chosen: a new machine (hypr/config/autostart.lua)
  icon_themes.py mode dark|light   switches to that version of the current theme, if it has one (switchwall.sh)

The theme comes first, also for games and the tray; what it doesn't draw keeps its own icon.
"""
import configparser
import json
import os
import re
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config")
DATA = [Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share")]
DATA += [Path(d) for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d]
FLATPAK = Path("/var/lib/flatpak/exports/share")
if FLATPAK not in DATA:
    DATA.append(FLATPAK)
BASES = [HOME / ".icons"] + [d / "icons" for d in DATA]
MAP = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "shell/app-icons.json"
DEFAULT = "Papirus"
SIZE = 48
MIN_COVERED = 10    # drawing fewer of your apps than this, it isn't an app theme (folders, cursors, symbolic)
PREVIEWS = 10
# The apps that tell themes apart best go first in the previews; the rest fill in
KNOWN = ("brave-desktop", "discord", "steam", "zed", "org.kde.dolphin", "kitty", "obsidian", "google-chrome", "org.gnome.Evolution",
         "evolution", "mpv", "virtualbox", "datagrip", "postman", "zen-browser", "proton-pass", "localsend", "nvim")


class Theme:
    """App folders of a theme, the closest to SIZE first."""
    cache = {}

    def __init__(self, name):
        self.name, self.label, self.inherits, self.dirs, self.tray_dirs = name, name, [], [], []
        ini = configparser.ConfigParser(interpolation=None, strict=False)
        roots = [b / name for b in BASES if (b / name).is_dir()]
        for root in roots:
            try:
                ini.read(root / "index.theme", encoding="utf-8")
            except (configparser.Error, UnicodeDecodeError):
                continue
        if not ini.has_section("Icon Theme"):
            return
        head = ini["Icon Theme"]
        self.label = head.get("Name", name)
        self.inherits = [i.strip() for i in head.get("Inherits", "").split(",") if i.strip()]
        ranked, tray = [], []
        for d in head.get("Directories", "").split(","):
            d = d.strip()
            if not ini.has_section(d) or "symbolic" in d:
                continue
            context = ini[d].get("Context", "").lower()
            if context not in ("applications", "apps", "status", "panel"):
                continue
            size, scale = ini[d].getint("Size", SIZE), ini[d].getint("Scale", 1)
            # A smaller picture would look blurry: larger ones are better than smaller ones
            (ranked if context.startswith("app") else tray).append((scale != 1, size < SIZE, abs(size - SIZE), d))
        self.dirs, self.tray_dirs = ([root / d for *_, d in sorted(kind) for root in roots if (root / d).is_dir()] for kind in (ranked, tray))

    @classmethod
    def get(cls, name):
        if name not in cls.cache:
            cls.cache[name] = cls(name)
        return cls.cache[name]

    def chain(self):
        """This theme and the ones it inherits from, without hicolor (that's each app's own icon)."""
        out, queue = [], [self.name]
        while queue:
            name = queue.pop(0)
            if name != "hicolor" and name not in out:
                out.append(name)
                queue += Theme.get(name).inherits
        return [Theme.get(n) for n in out]

    def own(self, icon):
        if "/" in icon:
            icon = Path(icon).stem
        for d in self.dirs:
            for ext in (".svg", ".png"):
                if (d / (icon + ext)).is_file():
                    return str(d / (icon + ext))
        return ""

    def tray(self, apps):
        """Tray icons of those apps (steam → steam_tray_mono), which aren't named after the app's own."""
        found = {}
        for t in self.chain():
            for d in t.tray_dirs:
                for f in d.iterdir():
                    if f.suffix in (".svg", ".png") and f.stem not in found and re.split(r"[-_]", f.stem)[0] in apps and f.is_file():
                        found[f.stem] = str(f)
        return found

    def find(self, icon):
        return next((p for t in self.chain() if (p := t.own(icon))), "")


def app_own(icon):
    """The icon the app installs."""
    if "/" in icon:
        return icon if Path(icon).is_file() else ""
    found = Theme.get("hicolor").own(icon)
    for d in DATA:
        for ext in (".svg", ".png"):
            found = found or (str(p) if (p := d / "pixmaps" / (icon + ext)).is_file() else "")
    return found


def is_game(icon):
    return icon.startswith("steam_icon_")


def app_icons():
    """Icon of each installed app and whether launchers show it. Some give a file instead of a name (/usr/…/tidal-hifi.png)."""
    seen, icons = set(), {}
    for folder in (d / "applications" for d in DATA):
        for f in sorted(folder.rglob("*.desktop")) if folder.is_dir() else ():
            key = str(f.relative_to(folder))
            if key in seen:
                continue
            seen.add(key)
            try:
                text = f.read_text(errors="replace").split("\n[Desktop Action", 1)[0]
            except OSError:
                continue
            icon = re.search(r"^Icon=(.+)$", text, re.M)
            if icon:
                hidden = re.search(r"^(NoDisplay|Hidden)=true", text, re.M | re.I)
                name = icon[1].strip()
                icons[name] = icons.get(name, False) or not hidden
    return icons


def setting(key):
    run = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", key], capture_output=True, text=True, timeout=5)
    return run.stdout.strip().strip("'")


def current():
    return setting("icon-theme")


def color_mode():
    return "light" if setting("color-scheme") == "prefer-light" else "dark"


def split(name):
    m = re.fullmatch(r"(.+?)[-_ ](dark|light)", name, re.I)
    return (m[1], m[2].lower()) if m else (name, "")


def installed():
    names = {p.name for b in BASES if b.is_dir() for p in b.iterdir() if (p / "index.theme").is_file()}
    return sorted(names - {"hicolor", "default"}, key=str.lower)


def variant(name, mode):
    """That theme's version for dark or light mode: Papirus + dark → Papirus-Dark; without one, the plain theme."""
    family, names = split(name)[0], installed()
    same = {split(n)[1]: n for n in names if split(n)[0].lower() == family.lower()}
    return same.get(mode) or same.get("") or name


def cmd_list():
    apps = [i for i, shown in app_icons().items() if shown and not is_game(i)]
    now, families, mode = current(), {}, color_mode()
    for name in installed():
        families.setdefault(split(name)[0].lower(), []).append(name)
    out, order = [], [i for i in KNOWN if i in apps] + sorted(i for i in apps if i not in KNOWN)
    own = {i: app_own(i) for i in order}
    for names in families.values():
        theme = Theme.get(now if now in names else variant(names[0], mode))
        drawn = {i: theme.find(i) for i in order}
        # A theme that only inherits its app icons would repeat another card
        if now not in names and (not theme.dirs or sum(map(bool, drawn.values())) < MIN_COVERED):
            continue
        out.append({"theme": theme.name, "label": re.sub(r"[-_ ](dark|light)$", "", theme.label, flags=re.I), "current": now in names,
                    "covered": sum(map(bool, drawn.values())), "total": len(order),
                    "previews": [p for i in order if (p := drawn[i] or own[i])][:PREVIEWS]})
    out.sort(key=lambda f: -f["covered"])
    print(json.dumps(out))


def cmd_map():
    theme = Theme.get(current())
    apps = app_icons()
    files = theme.tray(apps) | {i: theme.find(i) or app_own(i) for i in apps}
    text = json.dumps({i: p for i, p in sorted(files.items()) if p})
    if MAP.is_file() and MAP.read_text() == text:
        return
    MAP.parent.mkdir(parents=True, exist_ok=True)
    tmp = MAP.with_suffix(f".{os.getpid()}.tmp")
    tmp.write_text(text)
    tmp.replace(MAP)


def set_gtk(path, name):
    if not path.is_file():
        return
    text = path.read_text()
    new = re.sub(r"^gtk-icon-theme-name\s*=.*$", f"gtk-icon-theme-name={name}", text, flags=re.M)
    if new != text:
        tmp = path.with_name(path.name + ".tmp")
        tmp.write_text(new)
        tmp.chmod(path.stat().st_mode)
        tmp.replace(path.resolve())


def cmd_apply(name):
    if name not in installed():
        sys.exit(f"icon theme not found: {name}")
    if name == current():
        return
    subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", name], check=True, timeout=5)
    for v in ("gtk-3.0", "gtk-4.0"):
        set_gtk(CONFIG / v / "settings.ini", name)
    try:
        subprocess.run(["kwriteconfig6", "--file", "kdeglobals", "--group", "Icons", "--key", "Theme", name], check=True, timeout=5)
        # Open Qt/KDE apps read it again
        for group in range(6):
            subprocess.run(["dbus-send", "--session", "--type=signal", "/KIconLoader", "org.kde.KIconLoader.iconChanged", f"int32:{group}"],
                           timeout=5)
    except (OSError, subprocess.SubprocessError) as e:
        print(f"Qt/KDE not updated: {e}", file=sys.stderr)
    cmd_map()


def cmd_default():
    # dconf says nothing if it was never set; gsettings would answer with GNOME's default
    run = subprocess.run(["dconf", "read", "/org/gnome/desktop/interface/icon-theme"], capture_output=True, text=True, timeout=5)
    if run.returncode == 0 and not run.stdout.strip() and DEFAULT in installed():
        cmd_apply(variant(DEFAULT, color_mode()))


def main():
    match sys.argv[1:]:
        case ["list"]:
            cmd_list()
        case ["map"]:
            cmd_map()
        case ["apply", name]:
            cmd_apply(name)
        case ["default"]:
            cmd_default()
        case ["mode", ("dark" | "light") as mode]:
            cmd_apply(variant(current(), mode))
        case _:
            sys.exit(__doc__)


if __name__ == "__main__":
    main()
