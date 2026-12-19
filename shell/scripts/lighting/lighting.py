#!/usr/bin/env python3
"""Settings → Lighting: luces RGB sin apps del fabricante.

- Corsair iCUE LINK (ventiladores, bomba y pantalla del AIO): OpenLinkHub, servicio del sistema con API
  en 127.0.0.1:27003. Es lo único que queda corriendo; "power off" lo detiene (regla polkit, sin contraseña).
- Placa ASUS Aura y RAM: OpenRGB por línea de comandos; aplica y termina, nada queda en segundo plano.

Uso:
  lighting.py status              JSON con el estado de todo
  lighting.py apply '<json>'      aplica la escena (Config.options.lighting + colores del fondo)
  lighting.py power on|off        prende/apaga OpenLinkHub (off también apaga placa y RAM)
  lighting.py identify SERIAL CH  hace parpadear un ventilador de la cadena LINK
  lighting.py lcd-image SERIAL CH RUTA   convierte una imagen/GIF a 480×480 y la pone en la pantalla
  lighting.py rescan              vuelve a detectar placa y RAM (OpenRGB tarda unos segundos)
"""
import json
import re
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

API = "http://127.0.0.1:27003"
SERVICE = "openlinkhub.service"
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "shell", "openrgb-devices.json")
LCD_MAX = 5 * 1024 * 1024        # límite de subida de OpenLinkHub

# Efecto de Settings → perfil de OpenLinkHub / modo de OpenRGB
OLH_FX = {"static": "static", "wallpaper": "static", "breathing": "colorpulse", "cycle": "rainbow",
          "rainbow": "rainbowwave", "temp": "cpu-temperature", "spectrum": "colorwave", "off": "static"}
ORGB_FX = {"static": ["static", "direct"], "wallpaper": ["static", "direct"], "temp": ["static", "direct"],
           "breathing": ["breathing"], "cycle": ["spectrum cycle", "color cycle"], "rainbow": ["rainbow", "rainbow wave"],
           "spectrum": ["spectrum cycle", "rainbow"], "off": ["off"]}
LCD_MODES = {"liquid": 0, "cpu": 2, "gpu": 3, "both": 6, "clock": 9, "image": 10}


def run(cmd, timeout=30):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None


def api(path, payload=None, method=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(API + path, data=data, method=method or ("POST" if data else "GET"),
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=4) as r:
            return json.loads(r.read() or b"{}")
    except (OSError, ValueError):
        return None


def rgb(hexcolor):
    h = (hexcolor or "#ffffff").lstrip("#")[:6].ljust(6, "f")
    return {"red": int(h[0:2], 16), "green": int(h[2:4], 16), "blue": int(h[4:6], 16), "brightness": 1}


# ---------------------------------------------------------------- OpenLinkHub
def service_state():
    r = run(["systemctl", "show", SERVICE, "-p", "ActiveState", "-p", "MemoryCurrent", "-p", "CPUUsageNSec",
             "-p", "ActiveEnterTimestampMonotonic", "-p", "LoadState"])
    props = dict(l.split("=", 1) for l in (r.stdout if r else "").splitlines() if "=" in l)
    num = lambda k: int(props[k]) if props.get(k, "").isdigit() else 0
    up = time.monotonic() * 1e6 - num("ActiveEnterTimestampMonotonic")
    return {"installed": props.get("LoadState") == "loaded", "active": props.get("ActiveState") == "active",
            "memory": num("MemoryCurrent"),
            # CPU promedio desde que arrancó, en % de un núcleo
            "cpu": round(num("CPUUsageNSec") / 1e3 / up * 100, 2) if up > 0 and props.get("ActiveState") == "active" else 0}


def link_hubs():
    devices = (api("/api/devices/") or {}).get("devices") or {}
    hubs = []
    for serial, d in devices.items():
        dev = d.get("GetDevice") or {}
        members = dev.get("devices") or {}
        if not members:
            continue
        hubs.append({"serial": serial, "product": d.get("Product", ""),
                     "members": sorted(({"channel": m.get("channelId"), "name": m.get("name", ""), "label": m.get("label", ""),
                                         "rgb": m.get("rgb", ""), "temperature": m.get("temperature", 0),
                                         # campos sin etiqueta json en OpenLinkHub: salen con el nombre de Go
                                         "pump": bool(m.get("AIO")), "lcd": bool(m.get("LCDSerial"))}
                                        for m in members.values()), key=lambda m: m["channel"])})
    return hubs


def olh_apply(look, brightness, speed, lcd):
    for hub in link_hubs():
        serial = hub["serial"]
        fx, color = look["fx"], look["color"]
        profile = OLH_FX.get(fx, "static")
        start, end = rgb("#000000" if fx == "off" else color), rgb("#000000")
        if fx == "spectrum":
            end = rgb(look.get("color2") or color)
        if fx == "temp":                           # frío → caliente
            start, end = rgb("#2a5bff"), rgb("#ff2a2a")
        api("/api/color/change", {"deviceId": serial, "profile": profile, "startColor": start, "middleColor": rgb("#ffd21e"),
                                  "endColor": end, "speed": max(1, min(10, round(10 - (speed - 1) * 9 / 99))),
                                  "rgbMinTemp": 35, "rgbMaxTemp": 85}, "PUT")
        api("/api/color", {"deviceId": serial, "channelId": -1, "profile": profile})
        api("/api/brightness/gradual", {"deviceId": serial, "brightness": 0 if fx == "off" else int(brightness)})
        for m in hub["members"]:
            if m["lcd"] and lcd:
                if lcd.get("mode") == "off":
                    api("/api/lcd/brightness", {"deviceId": serial, "channelId": m["channel"], "brightness": 0})
                    continue
                api("/api/lcd", {"deviceId": serial, "channelId": m["channel"], "mode": LCD_MODES.get(lcd.get("mode"), 0)})
                api("/api/lcd/rotation", {"deviceId": serial, "channelId": m["channel"], "rotation": int(lcd.get("rotation", 0)) // 90})
                api("/api/lcd/brightness", {"deviceId": serial, "channelId": m["channel"], "brightness": int(lcd.get("brightness", 70))})


# ---------------------------------------------------------------- OpenRGB
def openrgb_devices(rescan=False):
    if not shutil.which("openrgb"):
        return []
    if not rescan and os.path.exists(CACHE):
        try:
            cached = json.load(open(CACHE))
            if cached:      # vacío = la detección anterior falló: se vuelve a intentar
                return cached
        except ValueError:
            pass
    # -l solo da los nombres (OpenRGB 1.1); -ld trae tipo y modos
    r = run(["openrgb", "--noautoconnect", "-ld"], timeout=60)
    devices, cur = [], None
    for line in (r.stdout if r else "").splitlines():
        head = re.match(r"^(\d+): (.+)$", line)     # "3: ASUS ROG …" (los serial del hub Corsair van sueltos)
        if head:
            cur = {"index": int(head[1]), "name": head[2].strip(), "type": "", "modes": []}
            devices.append(cur)
        elif cur and line.strip().startswith("Type:"):
            cur["type"] = line.split(":", 1)[1].strip()
        elif cur and line.strip().startswith("Modes:"):
            # Modes: [Direct] Off Static 'Spectrum Cycle' … (el actual entre corchetes)
            cur["modes"] = [m.strip("[]") for m in shlex.split(line.split(":", 1)[1])]
    for d in devices:
        t = d["type"].lower()
        d["kind"] = "board" if "motherboard" in t else "ram" if "dram" in t or "memory" in t else ""
    devices = [d for d in devices if d["kind"]]     # el resto (p. ej. el hub Corsair) no se toca
    os.makedirs(os.path.dirname(CACHE), exist_ok=True)
    json.dump(devices, open(CACHE, "w"))
    return devices


def pick_mode(dev, wanted):
    names = {m.lower(): m for m in dev["modes"]}
    return next((names[w] for w in wanted if w in names), None)


def openrgb_apply(looks, brightness, speed):
    """looks: {"board": {fx, color}, "ram": {...}}. Una sola llamada para todos (detectar tarda)."""
    args = []
    for dev in openrgb_devices():
        look = looks.get(dev["kind"])
        if not look:
            continue
        mode = pick_mode(dev, ORGB_FX.get(look["fx"], ["static"])) or pick_mode(dev, ["direct", "static"])
        if not mode:
            continue
        args += ["-d", str(dev["index"]), "-m", mode]
        if look["fx"] != "off":
            args += ["-c", look["color"].lstrip("#")[:6], "-b", str(int(brightness)), "-s", str(int(speed))]
    if args:
        run(["openrgb", "--noautoconnect"] + args, timeout=60)


# ---------------------------------------------------------------- comandos
def looks_from(cfg):
    scene = cfg.get("scene", {})
    wp = cfg.get("wallpaper") or ["#7aa2f7", "#bb9af7"]
    on = cfg.get("enabled", True)
    out = {}
    for key in ("link", "board", "ram"):
        d = cfg.get("devices", {}).get(key, {})
        look = dict(scene) if d.get("follow", True) else {"fx": d.get("fx", "static"), "color": d.get("color", "#ffffff")}
        if look.get("fx") == "wallpaper":
            look["color"] = wp[0]
        look["color2"] = wp[1] if look.get("fx") in ("wallpaper", "spectrum") else look.get("color")
        if not on:
            look["fx"] = "off"
        look.setdefault("color", "#ffffff")
        out[key] = look
    return out


def cmd_apply(cfg):
    looks = looks_from(cfg)
    bri, spd = cfg.get("scene", {}).get("brightness", 80), cfg.get("scene", {}).get("speed", 45)
    if service_state()["active"]:
        olh_apply(looks["link"], bri, spd, cfg.get("lcd") if cfg.get("enabled", True) else {"mode": "off"})
    openrgb_apply({"board": looks["board"], "ram": looks["ram"]}, bri, spd)


def cmd_power(on, cfg):
    if on:
        if service_state()["installed"]:
            run(["systemctl", "start", "--no-ask-password", SERVICE])
            for _ in range(20):                   # espera a que la API conteste
                if api("/api/devices/") is not None:
                    break
                time.sleep(0.5)
        cmd_apply(cfg)
    else:
        if service_state()["active"]:
            olh_apply({"fx": "off", "color": "#000000"}, 0, 50, {"mode": "off"})
        openrgb_apply({"board": {"fx": "off", "color": "#000000"}, "ram": {"fx": "off", "color": "#000000"}}, 0, 0)
        run(["systemctl", "stop", "--no-ask-password", SERVICE])


def cmd_identify(serial, channel):
    member = next((m for h in link_hubs() if h["serial"] == serial for m in h["members"] if m["channel"] == channel), None)
    if not member:
        return
    api("/api/color", {"deviceId": serial, "channelId": channel, "profile": "rainbow"})
    time.sleep(2.5)
    api("/api/color", {"deviceId": serial, "channelId": channel, "profile": member["rgb"] or "static"})


def cmd_lcd_image(serial, channel, path):
    """480×480 recortada al centro; si pasa de 5 MB baja cuadros por segundo y tamaño."""
    if not shutil.which("ffmpeg") or not os.path.exists(path):
        return print(json.dumps({"ok": False, "error": "ffmpeg or the file is missing"}))
    name = "shell" + str(int(time.time()))     # OpenLinkHub solo acepta nombres alfanuméricos
    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, name + ".gif")
        for size, fps in ((480, 20), (400, 15), (320, 12), (240, 10)):
            run(["ffmpeg", "-v", "error", "-y", "-i", path, "-vf",
                 f"crop='min(iw,ih)':'min(iw,ih)',scale={size}:{size}:flags=lanczos,fps={fps},split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=diff_mode=rectangle",
                 "-loop", "0", out], timeout=300)
            if os.path.exists(out) and os.path.getsize(out) <= LCD_MAX:
                break
        else:
            return print(json.dumps({"ok": False, "error": "Couldn't fit the image under 5 MB"}))
        r = run(["curl", "-s", "-F", f"animationFile=@{out}", API + "/api/lcd/upload"], timeout=60)
    api("/api/lcd/image", {"deviceId": serial, "channelId": channel, "image": name})
    api("/api/lcd", {"deviceId": serial, "channelId": channel, "mode": LCD_MODES["image"]})
    print(json.dumps({"ok": bool(r and r.returncode == 0), "name": name}))


def cmd_status():
    svc = service_state()
    i2c = sorted(f for f in os.listdir("/dev") if f.startswith("i2c-")) if os.path.isdir("/dev") else []
    print(json.dumps({
        "olh": dict(svc, hubs=link_hubs() if svc["active"] else []),
        "openrgb": {"installed": bool(shutil.which("openrgb")), "devices": openrgb_devices()},
        "i2c": {"loaded": bool(i2c), "access": bool(i2c) and all(os.access("/dev/" + f, os.R_OK | os.W_OK) for f in i2c)},
        "polkit": os.path.exists("/etc/polkit-1/rules.d/50-shell-lighting.rules"),
    }))


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"
    if cmd == "status":
        cmd_status()
    elif cmd == "apply":
        cmd_apply(json.loads(argv[2]))
    elif cmd == "power":
        cmd_power(argv[2] == "on", json.loads(argv[3]) if len(argv) > 3 else {})
    elif cmd == "identify":
        cmd_identify(argv[2], int(argv[3]))
    elif cmd == "lcd-image":
        cmd_lcd_image(argv[2], int(argv[3]), argv[4])
    elif cmd == "rescan":
        print(json.dumps(openrgb_devices(rescan=True)))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
