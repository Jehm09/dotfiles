#!/usr/bin/env python3
"""Settings → Lighting: luces RGB sin apps del fabricante.

- Corsair iCUE LINK (ventiladores, bomba y pantalla del AIO): OpenLinkHub, servicio del sistema con API
  en 127.0.0.1:27003. Es lo único que queda corriendo; "power off" lo detiene (regla polkit, sin contraseña).
- Placa ASUS Aura y RAM: OpenRGB por línea de comandos; aplica y termina, nada queda en segundo plano.

Uso:
  lighting.py status              JSON con el estado de todo
  lighting.py apply '<json>'      aplica la escena (Config.options.lighting + colores del fondo)
  lighting.py power on|off        prende/apaga OpenLinkHub (off también apaga placa y RAM)
  lighting.py fans Quiet|Balanced|Performance   velocidad de ventiladores y bomba
  lighting.py identify SERIAL CH  hace parpadear un ventilador de la cadena LINK
  lighting.py find SERIAL CH      solo ese ventilador, parpadeando en blanco (Layout → Find my fans)
  lighting.py lcd-image SERIAL CH RUTA [OPTS]   imagen/GIF a 480×480 (OPTS: {"crop": {x,y,size}, "start": s, "len": s})
  lighting.py rescan              vuelve a detectar placa y RAM (OpenRGB tarda unos segundos)
"""
import json
import math
import re
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import urllib.request

API = "http://127.0.0.1:27003"
SERVICE = "openlinkhub.service"
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "shell", "openrgb-devices.json")
LCD_MAX = 5 * 1024 * 1024        # límite de subida de OpenLinkHub
# Copia de lo que quedó en la pantalla para Settings: un nombre nuevo por subida (Qt sigue leyendo el archivo
# viejo si se pisa el mismo, y la vista previa mezclaba el GIF anterior)
LCD_SHOWN_DIR = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "shell", "lcd")

# Efecto de Settings → perfil de OpenLinkHub (ver olh_effect) / modo de OpenRGB. El hub LINK no tiene
# rainbowwave ni colorwave (no hacían nada) y colorpulse va de un color a negro y salta de golpe al color.
ORGB_FX = {"static": ["static", "direct"], "wallpaper": ["static", "direct"], "temp": ["static", "direct"],
           "breathing": ["breathing"], "cycle": ["spectrum cycle", "color cycle"], "rainbow": ["rainbow", "rainbow wave"],
           "spectrum": ["static", "direct"], "spin": ["chase fade", "chase"], "off": ["off"],
           # placa y RAM no tienen estos efectos: el más parecido que traen
           **{fx: ["chase fade", "chase"] for fx in ("marquee", "spinner", "arc", "wave", "rotarystack", "sequential", "circleshift")},
           # "Random Flicker" de la RAM/placa no usa el color (elige colores al azar): estos van con su color
           "storm": ["static", "direct"], "flickering": ["static", "direct"], "rain": ["breathing"],
           **{fx: ["spectrum cycle", "rainbow"] for fx in ("watercolor", "nebula", "colorwarp", "rotator")},
           **{fx: ["rainbow", "spectrum cycle"] for fx in ("pastel", "spiral", "pastelspiral")},
           "colorpulse": ["breathing"], "liquid": ["static", "direct"],
           # por ventilador (Split, Fade across, Music): placa y RAM quedan en el color 1
           **{fx: ["static", "direct"] for fx in ("split", "fade", "music")}}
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


def led(hexcolor):
    """Color de pantalla → color para LEDs. Los LEDs son lineales: sin corregir la gama, el poco verde y azul de un rojo
    de pantalla (#ff2a2a) se ve como rosado. Devuelve "rrggbb"."""
    h = (hexcolor or "#ffffff").lstrip("#")[:6].ljust(6, "f")
    return "".join(f"{round((int(h[i:i + 2], 16) / 255) ** 2.2 * 255):02x}" for i in (0, 2, 4))


def rgb(hexcolor):
    h = led(hexcolor)
    return {"red": int(h[0:2], 16), "green": int(h[2:4], 16), "blue": int(h[4:6], 16), "brightness": 1}


# ---------------------------------------------------------------- OpenLinkHub
CPU_SAMPLE = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "shell-lighting-cpu.json")


def service_state():
    """memory: RAM del proceso (VmRSS; MemoryCurrent de systemd suma la caché de disco). cpu: % de un núcleo desde la
    lectura anterior (Settings lee cada 3 s); el promedio desde que arrancó incluía la carga inicial de las imágenes."""
    r = run(["systemctl", "show", SERVICE, "-p", "ActiveState", "-p", "CPUUsageNSec", "-p", "MainPID", "-p", "LoadState"])
    props = dict(l.split("=", 1) for l in (r.stdout if r else "").splitlines() if "=" in l)
    num = lambda k: int(props[k]) if props.get(k, "").isdigit() else 0
    active = props.get("ActiveState") == "active"
    rss = 0
    try:
        rss = next(int(l.split()[1]) * 1024 for l in open(f"/proc/{num('MainPID')}/status") if l.startswith("VmRSS:"))
    except (OSError, StopIteration, ValueError):
        pass
    now, used, cpu = time.monotonic(), num("CPUUsageNSec"), 0.0
    try:
        prev = json.load(open(CPU_SAMPLE))
        if prev["pid"] == num("MainPID") and now > prev["t"]:
            # Porcentaje de todo el procesador (como el System monitor), no de un núcleo
            cpu = (used - prev["ns"]) / 1e9 / (now - prev["t"]) / (os.cpu_count() or 1) * 100
    except (OSError, ValueError, KeyError):
        pass
    try:
        json.dump({"pid": num("MainPID"), "t": now, "ns": used}, open(CPU_SAMPLE, "w"))
    except OSError:
        pass
    return {"installed": props.get("LoadState") == "loaded", "active": active,
            "memory": rss if active else 0, "cpu": round(max(0.0, cpu), 1) if active else 0}


def led_counts(serial):
    """LEDs de cada canal del hub (los QX tienen 34, la bomba con pantalla 44): de la base de OpenLinkHub."""
    try:
        devs = json.load(open(f"/var/lib/openlinkhub/database/led/{serial}.json")).get("devices") or {}
        return {int(k): int(v.get("ledChannels") or 34) for k, v in devs.items()}
    except (OSError, ValueError):
        return {}


def link_hubs():
    devices = (api("/api/devices/") or {}).get("devices") or {}
    hubs = []
    for serial, d in devices.items():
        dev = d.get("GetDevice") or {}
        members = dev.get("devices") or {}
        if not members:
            continue
        leds = led_counts(serial)
        hubs.append({"serial": serial, "product": d.get("Product", ""),
                     "members": sorted(({"channel": m.get("channelId"), "name": m.get("name", ""), "label": m.get("label", ""),
                                         "leds": leds.get(m.get("channelId"), 44 if m.get("AIO") else 34),
                                         "rgb": m.get("rgb", ""), "temperature": m.get("temperature", 0), "rpm": m.get("rpm", 0),
                                         # campos sin etiqueta json en OpenLinkHub: salen con el nombre de Go
                                         "pump": bool(m.get("AIO")), "lcd": bool(m.get("LCDSerial"))}
                                        for m in members.values()), key=lambda m: m["channel"])})
    return hubs


# Velocidad de ventiladores y bomba (Settings → Lighting → Fans). Quiet y Performance son de OpenLinkHub y miden la
# CPU; Balanced es propio y mide el líquido como "Equilibrado" de iCUE: ~60% (~1450 RPM en los QX) a 35 °C.
FAN_PROFILES = ("Quiet", "Balanced", "Performance", "Custom", "Max")
BALANCED = {"fans": [(20, 50), (30, 55), (35, 60), (40, 70), (45, 85), (50, 100), (60, 100)],
            "pump": [(20, 70), (35, 75), (45, 90), (50, 100), (60, 100)]}


# Max: ventiladores y bomba al 100% (alertas de temperatura). Propio y no el aioCriticalTemperature de OpenLinkHub,
# que olh_heal_speed trata como "quedó trabado"
CURVES = {"Balanced": BALANCED, "Max": {"fans": [(0, 100), (65, 100)], "pump": [(0, 100), (65, 100)]}}

# Custom: la curva propia de Settings (mockup 30), con mínimos de seguridad: la bomba nunca baja de 50 % y desde
# 55 °C de líquido todo va al 100 % aunque la curva diga menos
PUMP_MIN, FULL_AT = 50, 55


def safe_curve(curve):
    out = {}
    for kind in ("fans", "pump"):
        pts = sorted((min(100, max(0, float(x))), min(100, max(0, float(y)))) for x, y in ((curve or {}).get(kind) or BALANCED[kind]))
        pts = [(round(x), round(max(y, PUMP_MIN) if kind == "pump" else y)) for x, y in pts if x < FULL_AT]
        out[kind] = pts + [(FULL_AT, 100), (60, 100)]
    return out


def cmd_curves():
    """Curvas para Settings: Balanced (propia) y Quiet/Performance tal como las tiene OpenLinkHub (miden la CPU)."""
    presets = {"Balanced": {"sensor": "Liquid", **BALANCED}}
    existing = (api("/api/temperatures/") or {}).get("data") or {}
    for name in ("Quiet", "Performance"):
        pts = (existing.get(name) or {}).get("points") or {}
        if pts.get("0") and pts.get("1"):
            presets[name] = {"sensor": existing[name].get("sensorString") or "CPU",
                             "pump": [(p["x"], p["y"]) for p in pts["0"]], "fans": [(p["x"], p["y"]) for p in pts["1"]]}
    return {"Balanced": BALANCED, "pumpMin": PUMP_MIN, "fullAt": FULL_AT, "presets": presets}


def set_custom(curve):
    CURVES["Custom"] = safe_curve(curve)


def olh_fan_profile(name):
    name = name if name in FAN_PROFILES else "Balanced"
    if name == "Custom" and name not in CURVES:
        set_custom(None)
    if name in CURVES:
        existing = (api("/api/temperatures/") or {}).get("data") or {}
        if name not in existing:
            api("/api/temperatures/new", {"profile": name, "sensor": 2, "static": False, "linear": False, "zeroRpm": False})
        # Custom cambia cuando se edita: su gráfico se vuelve a mandar siempre
        if name not in existing or name == "Custom":
            for kind, points in ((0, CURVES[name]["pump"]), (1, CURVES[name]["fans"])):
                api("/api/temperatures/updateGraph", {"profile": name, "updateType": kind,
                                                      "points": [{"x": x, "y": y} for x, y in points]}, "PUT")
    return name


def olh_set_fans(name):
    name = olh_fan_profile(name)
    for hub in link_hubs():
        api("/api/speed", {"deviceId": hub["serial"], "channelId": -1, "profile": name})


def olh_heal_speed(fans="Balanced"):
    """Si quedó guardado el perfil de emergencia (aioCriticalTemperature) con el refrigerante normal, vuelve al elegido."""
    for hub in link_hubs():
        pump = next((m for m in hub["members"] if m["pump"]), None)
        temp = pump["temperature"] if pump else 0
        for _ in range(10):                  # recién arrancado, OpenLinkHub tarda en leer la temperatura
            if not pump or temp > 1:
                break
            time.sleep(0.5)
            pump = next((m for h in link_hubs() if h["serial"] == hub["serial"] for m in h["members"] if m["pump"]), None)
            temp = pump["temperature"] if pump else 0
        devices = ((api("/api/devices/") or {}).get("devices") or {}).get(hub["serial"], {}).get("GetDevice", {}).get("devices") or {}
        stuck = any(m.get("profile") == "aioCriticalTemperature" for m in devices.values())
        if stuck and 1 < temp < 45:
            api("/api/speed", {"deviceId": hub["serial"], "channelId": -1, "profile": olh_fan_profile(fans)})


def hue_shift(hexcolor, degrees):
    import colorsys
    h = (hexcolor or "#ffffff").lstrip("#")[:6]
    hh, l, sat = colorsys.rgb_to_hls(*(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)))
    return "#" + "".join(f"{round(c * 255):02x}" for c in colorsys.hls_to_rgb((hh + degrees / 360) % 1, l, sat))


def zones(colors):
    """Paradas del perfil gradient de OpenLinkHub (repartidas en el tiempo, vuelve de la última a la primera)."""
    return {str(i): dict(rgb(c), position=round(i / len(colors), 3)) for i, c in enumerate(colors)}


# Más efectos del hub: fx → (perfil de OpenLinkHub, segundos por vuelta con la velocidad al 45%, color final).
# Visor no está: el perfil existe pero el hub LINK no lo dibuja (lsh.go 0.9.7 no tiene ese caso).
# El color final: "same" = el elegido, "black" = apagado, "near"/"far" = el elegido corrido 40°/90° de tono.
# La vista previa de Settings (lightfx.js → ring) los dibuja con las mismas cuentas que OpenLinkHub 0.9.7.
OLH_MORE = {
    "marquee": ("marquee", 5, "same"), "spinner": ("spinner", 1, "same"), "arc": ("arc", 2, "near"),
    "wave": ("wave", 5, "same"), "rain": ("rain", 2, "near"),
    "storm": ("storm", 4, "white"), "flickering": ("flickering", 1, "same"), "watercolor": ("watercolor", 8, "same"),
    "nebula": ("nebula", 5, "same"), "colorwarp": ("colorwarp", 3, "same"), "pastel": ("pastelrainbow", 4, "same"),
    "spiral": ("spiralrainbow", 2, "same"), "pastelspiral": ("pastelspiralrainbow", 2, "same"),
    "rotator": ("rotator", 5, "same"), "rotarystack": ("rotarystack", 5, "near"), "sequential": ("sequential", 5, "black"),
    "circleshift": ("circleshift", 5, "far"), "colorpulse": ("colorpulse", 2, "black"),
}


def olh_effect(look, speed):
    """Perfil de OpenLinkHub y lo que se le manda. Los tiempos imitan la vista previa de Settings (lightfx.js):
    sp = 0.2 + speed / 40. OpenLinkHub mide `speed` en segundos (1–10)."""
    fx, color = look["fx"], look["color"]
    two = look.get("color2") or ""          # segundo color elegido ("" = el automático de siempre)
    sp = 0.2 + speed / 40
    secs = lambda x: round(max(1.0, min(10.0, x)), 2)
    black = rgb("#000000")
    if fx == "off":
        return "static", {"startColor": black, "endColor": black, "speed": 1}
    if fx == "breathing":           # de ida y vuelta entre el color y el segundo o apagado (colorshift), sin saltos
        return "colorshift", {"startColor": rgb(color), "endColor": rgb(two) if two else black, "speed": secs(math.pi / (2 * sp))}
    if fx == "cycle":               # todo el PC del mismo color, recorriendo el círculo de colores
        wheel = ["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff", "#ff00ff"]
        return "gradient", {"startColor": rgb(color), "endColor": rgb(color), "speed": secs(9 / sp), "colorZones": zones(wheel)}
    if fx == "rainbow":             # arcoíris girando en cada ventilador
        return "rainbow", {"startColor": rgb(color), "endColor": rgb(color), "speed": secs(6 / sp)}
    if fx == "spectrum":            # los colores elegidos (2–4) o el color yendo y viniendo hacia sus vecinos (±50°)
        stops = [color, two] + [c for c in look.get("stops") or [] if c] if two else [color, hue_shift(color, 50), color, hue_shift(color, -50)]
        return "gradient", {"startColor": rgb(color), "endColor": rgb(color), "speed": secs(2 * math.pi / sp), "colorZones": zones(stops)}
    if fx == "spin":                # una luz que da vueltas en el aro; con segundo color cambia de 1 a 2 alrededor
        return "circle", {"startColor": rgb(color), "endColor": rgb(two or color), "speed": secs(2.5 / sp)}
    if fx in OLH_MORE:              # el resto de efectos del hub, tal cual
        profile, base, end = OLH_MORE[fx]
        end = two or {"same": color, "black": "#000000", "white": "#ffffff", "near": hue_shift(color, 40), "far": hue_shift(color, 90)}[end]
        start = "#ffffff" if fx == "rotator" else color
        return profile, {"startColor": rgb(start), "endColor": rgb(end), "speed": secs(base * 1.325 / sp)}
    if fx == "liquid":              # frío → caliente según el líquido del AIO (cambia despacio)
        return "liquid-temperature", {"startColor": rgb("#2a5bff"), "endColor": rgb("#ff2a2a"), "speed": 4}
    if fx == "temp":                # frío → caliente según la CPU
        return "cpu-temperature", {"startColor": rgb("#2a5bff"), "endColor": rgb("#ff2a2a"), "speed": 4}
    return "static", {"startColor": rgb(color), "endColor": rgb(color), "speed": 1}


# Split, Fade across y Music: un color por ventilador con el perfil por LED ("led") de OpenLinkHub. Dónde está cada
# uno sale del Layout (igual que place() en lightingfx.js); Music lo va cambiando Lighting.qml con lo que suena.
PER_FAN_FX = ("split", "fade", "music")


def place(slot, layout):
    if not slot or slot == "pump":
        return 0.5, 0
    side, _, i = slot.partition("-")
    i, n = int(i or 1), int(layout.get(side) or 1)
    return {"top": (1.0, 1), "rear": (0.8, 1), "bottom": (0.0, 0),
            "front": (0.85 - 0.7 * (i - 1) / (n - 1) if n > 1 else 0.5, 0)}.get(side, (0.5, 0))


def mix(a, b, f):
    a, b = a.lstrip("#"), b.lstrip("#")
    return "#" + "".join(f"{round(int(a[k:k + 2], 16) + (int(b[k:k + 2], 16) - int(a[k:k + 2], 16)) * f):02x}" for k in (0, 2, 4))


def per_fan_color(look, slot, layout, index, count):
    color, two = look["color"], look.get("color2") or ""
    if slot is None:                 # sin ubicar en el Layout: alterna / reparte por orden
        pos, group = (index / max(1, count - 1)), index % 2
    else:
        pos, group = place(slot, layout)
    if look["fx"] == "split":
        return (two or hue_shift(color, 180)) if group else color
    if look["fx"] == "fade":
        return mix(color, two or hue_shift(color, 90), pos)
    return mix("#000000", color, 0.25)          # music: tenue hasta que algo suene


def olh_apply_per_fan(hub, look, layout):
    slots = (layout or {}).get("slots") or {}
    members = hub["members"]
    for n, m in enumerate(members):
        c = led(per_fan_color(look, slots.get(f'{hub["serial"]}:{m["channel"]}'), layout or {}, n, len(members)))
        r, g, b = (int(c[k:k + 2], 16) for k in (0, 2, 4))
        api("/api/color/setLedData", {"deviceId": hub["serial"], "channelId": m["channel"], "subDeviceId": 0, "save": True,
                                      "colorZones": {str(i): {"red": r, "green": g, "blue": b} for i in range(m.get("leds") or 34)}})
    api("/api/color", {"deviceId": hub["serial"], "channelId": -1, "profile": "led"})


def olh_apply(look, brightness, speed, lcd, layout=None):
    for hub in link_hubs():
        serial = hub["serial"]
        fx = look["fx"]
        if fx in PER_FAN_FX:
            olh_apply_per_fan(hub, look, layout)
        else:
            profile, data = olh_effect(look, speed)
            api("/api/color/change", dict({"deviceId": serial, "profile": profile, "middleColor": rgb("#ffd21e"),
                                           "rgbMinTemp": 35, "rgbMaxTemp": 85}, **data), "PUT")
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
ORGB_USER = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "OpenRGB", "OpenRGB.json")
# Config propia de OpenRGB (--config): solo detectores de placa y RAM. Con todos, cada orden tardaba ~10 s (detecta
# mouse, receptor Logitech…) y le hablaba al hub Corsair mientras lo maneja OpenLinkHub → lecturas basura del
# refrigerante (200 °C) y OpenLinkHub en modo crítico (todo al 100%). La config del usuario no se toca.
ORGB_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "shell", "openrgb")
ORGB_KEEP = ("dram", "motherboard", "aura", "mystic light", "rgb fusion", "polychrome")


def keep_detector(name):
    return any(k in name.lower() for k in ORGB_KEEP) and "corsair" not in name.lower()


def openrgb_config():
    path = os.path.join(ORGB_DIR, "OpenRGB.json")
    if os.path.exists(path):
        # OpenRGB agrega encendidos los detectores que no conoce (salían Das Keyboard, Chakram, HYTE…): se apagan
        try:
            cfg = json.load(open(path))
            det = cfg["Detectors"]["detectors"]
            extra = [n for n, on in det.items() if on and not keep_detector(n)]
            if extra:
                det.update({n: False for n in extra})
                json.dump(cfg, open(path, "w"), indent=4)
        except (OSError, ValueError, KeyError, TypeError):
            pass
        return ORGB_DIR
    try:
        names = list(json.load(open(ORGB_USER))["Detectors"]["detectors"])
    except (OSError, ValueError, KeyError):
        names = []
    names = names or ["Corsair iCUE Link System Hub"]
    detectors = {n: keep_detector(n) for n in names}
    os.makedirs(ORGB_DIR, exist_ok=True)
    json.dump({"Detectors": {"detectors": detectors}}, open(path, "w"), indent=4)
    if os.path.exists(CACHE):
        os.remove(CACHE)       # con otros detectores cambian los índices
    return ORGB_DIR


def openrgb(*args, timeout=60):
    return run(["openrgb", "--config", openrgb_config(), "--noautoconnect", *args], timeout=timeout)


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
    r = openrgb("-ld")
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


def openrgb_apply(looks, brightness, speed, tries=1):
    """looks: {"board": {fx, color}, "ram": {...}}. Una sola llamada para todos (detectar tarda).
    tries > 1 (al encender): si un USB trabado cuelga la detección (el Bluetooth MediaTek al venir de Windows
    se reinicia más de un minuto), se corta a los 25 s y se reintenta."""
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
            args += ["-c", led(look["color"]), "-b", str(int(brightness)), "-s", str(int(speed))]
    if not args:
        return
    for i in range(tries):
        if openrgb(*args, timeout=25 if tries > 1 else 60) is not None:
            return
        time.sleep(5)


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
        look.setdefault("color2", "")
        if not on:
            look["fx"] = "off"
        look.setdefault("color", "#ffffff")
        out[key] = look
    return out


def cmd_apply(cfg, rgb_tries=1):
    """rgb_tries = 0: sin la placa ni la RAM (al encender van aparte, a la vez que arranca OpenLinkHub)."""
    set_custom(cfg.get("customCurve"))
    looks = looks_from(cfg)
    bri, spd = cfg.get("scene", {}).get("brightness", 80), cfg.get("scene", {}).get("speed", 45)
    if service_state()["active"]:
        olh_heal_speed(cfg.get("fans", "Balanced"))
        olh_apply(looks["link"], bri, spd, cfg.get("lcd") if cfg.get("enabled", True) else {"mode": "off"}, cfg.get("layout"))
    if rgb_tries:
        openrgb_apply({"board": looks["board"], "ram": looks["ram"]}, bri, spd, rgb_tries)


POLKIT_STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "shell", "lighting-polkit")


def systemctl(verb):
    """start/stop sin contraseña; anota si la regla de polkit dejó hacerlo (la carpeta de reglas no se puede leer)."""
    r = run(["systemctl", verb, "--no-ask-password", SERVICE])
    os.makedirs(os.path.dirname(POLKIT_STATE), exist_ok=True)
    with open(POLKIT_STATE, "w") as f:
        f.write("1" if r and r.returncode == 0 else "0")


def polkit_ok():
    try:
        return open(POLKIT_STATE).read().strip() == "1"
    except OSError:
        return False


def cmd_fans(name, curve=None):
    set_custom(curve)
    if service_state()["active"]:
        olh_set_fans(name)


def cmd_power(on, cfg):
    set_custom(cfg.get("customCurve"))
    if on:
        # Placa y RAM primero y en paralelo: no esperan a que OpenLinkHub arranque (antes quedaban para el final)
        looks, scene = looks_from(cfg), cfg.get("scene", {})
        board = threading.Thread(target=openrgb_apply, args=({"board": looks["board"], "ram": looks["ram"]},
                                                             scene.get("brightness", 80), scene.get("speed", 45), 6))
        board.start()
        if service_state()["installed"]:
            systemctl("start")
            # Espera a que la API conteste (1–25 s según las imágenes del LCD) y, después, al hub: la API responde
            # con la lista vacía ~1 s antes de registrarlo, y la escena aplicada ahí no llegaba a los ventiladores
            for _ in range(120):
                if api("/api/devices/") is not None:
                    break
                time.sleep(0.5)
            for _ in range(40):
                if any(h["members"] for h in link_hubs()):
                    break
                time.sleep(0.5)
            olh_set_fans(cfg.get("fans", "Balanced"))
        cmd_apply(cfg, rgb_tries=0)
        board.join()
    else:
        if service_state()["active"]:
            olh_apply({"fx": "off", "color": "#000000"}, 0, 50, {"mode": "off"})
        openrgb_apply({"board": {"fx": "off", "color": "#000000"}, "ram": {"fx": "off", "color": "#000000"}}, 0, 0)
        systemctl("stop")


def cmd_heal(cfg):
    """OpenLinkHub quedó leyendo basura del hub (líquido a 200+ °C → ventiladores al máximo): reiniciarlo lo
    vuelve a inicializar. Pasa si otro programa (p. ej. `openrgb` a mano) le habla al hub mientras lo maneja."""
    if service_state()["active"]:
        systemctl("stop")
        time.sleep(1)
    cmd_power(True, cfg)


def cmd_identify(serial, channel):
    member = next((m for h in link_hubs() if h["serial"] == serial for m in h["members"] if m["channel"] == channel), None)
    if not member:
        return
    api("/api/color", {"deviceId": serial, "channelId": channel, "profile": "rainbow"})
    time.sleep(2.5)
    api("/api/color", {"deviceId": serial, "channelId": channel, "profile": member["rgb"] or "static"})


def cmd_find(serial, channel):
    """Settings → Layout → Find my fans: ese ventilador parpadea en blanco y el resto se apaga. Lo devuelve a la
    escena el próximo apply (Settings lo pide al terminar)."""
    api("/api/color/change", {"deviceId": serial, "profile": "colorshift", "startColor": rgb("#ffffff"), "endColor": rgb("#000000"),
                              "middleColor": rgb("#ffffff"), "speed": 1, "rgbMinTemp": 35, "rgbMaxTemp": 85}, "PUT")
    for hub in link_hubs():
        if hub["serial"] != serial:
            continue
        for m in hub["members"]:
            api("/api/color", {"deviceId": serial, "channelId": m["channel"], "profile": "colorshift" if m["channel"] == channel else "off"})


def gif(src, out, size, fps):
    run(["ffmpeg", "-v", "error", "-y", "-i", src, "-vf",
         f"scale={size}:{size}:flags=lanczos,fps={fps},split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=diff_mode=rectangle",
         "-loop", "0", out], timeout=300)
    return os.path.getsize(out) if os.path.exists(out) else LCD_MAX + 1


# De mejor a peor; el GIF entra entero (sin recortar la duración), así que uno largo baja de tamaño y cuadros
LCD_STEPS = ((480, 20), (480, 15), (400, 15), (360, 12), (320, 12), (280, 10), (240, 10), (240, 8), (200, 8), (160, 6))


def cmd_lcd_image(serial, channel, path, opts=None):
    """480×480 del encuadre elegido en Settings (o el centro), bajo 5 MB. opts: {crop: {x, y, size}, start, len}
    en px del original y segundos. El original se lee una sola vez (uno de 300 MB tarda ~5 s en decodificarse); una
    pasada chica estima el peso y se codifica directo el mejor paso que entra."""
    if not shutil.which("ffmpeg") or not os.path.exists(path):
        return print(json.dumps({"ok": False, "error": "ffmpeg or the file is missing"}))
    # Siempre el mismo nombre: OpenLinkHub guarda cada imagen subida y al arrancar decodifica TODOS los cuadros de
    # todos los GIF (con varios, 1.2 GB y ~25 s). Subir con el mismo nombre pisa el archivo y la copia en memoria.
    name = "shell"
    with tempfile.TemporaryDirectory() as tmp:
        src, out = os.path.join(tmp, "src.mkv"), os.path.join(tmp, name + ".gif")
        crop = (opts or {}).get("crop") or {}
        box = (f"crop={int(crop['size'])}:{int(crop['size'])}:{int(crop['x'])}:{int(crop['y'])}" if crop.get("size")
               else "crop='min(iw,ih)':'min(iw,ih)'")
        start, length = float((opts or {}).get("start") or 0), float((opts or {}).get("len") or 0)
        clip = (["-ss", str(start)] if start > 0 else []) + (["-t", str(length)] if length > 0 else [])
        run(["ffmpeg", "-v", "error", "-y", *clip, "-i", path,
             "-vf", f"{box},scale=480:480:flags=lanczos,fps=20", "-c:v", "ffv1", src], timeout=300)
        probe = gif(src, os.path.join(tmp, "probe.gif"), 160, 6)
        fits = [st for st in LCD_STEPS if probe * (st[0] / 160) ** 2 * st[1] / 6 <= LCD_MAX * 0.9]
        first = LCD_STEPS.index(fits[0]) if fits else len(LCD_STEPS) - 1
        for size, fps in LCD_STEPS[first:]:
            if gif(src, out, size, fps) <= LCD_MAX:
                break
        else:
            return print(json.dumps({"ok": False, "error": "Couldn't fit the image under 5 MB"}))
        r = run(["curl", "-s", "-F", f"animationFile=@{out}", API + "/api/lcd/upload"], timeout=60)
        shown = ""
        if r and r.returncode == 0:
            os.makedirs(LCD_SHOWN_DIR, exist_ok=True)
            for old in os.listdir(LCD_SHOWN_DIR):
                os.remove(os.path.join(LCD_SHOWN_DIR, old))
            shown = os.path.join(LCD_SHOWN_DIR, f"screen-{time.time_ns()}.gif")
            shutil.copyfile(out, shown)
    api("/api/lcd/image", {"deviceId": serial, "channelId": channel, "image": name})
    api("/api/lcd", {"deviceId": serial, "channelId": channel, "mode": LCD_MODES["image"]})
    print(json.dumps({"ok": bool(shown), "name": name, "shown": shown}))


def cmd_status():
    svc = service_state()
    i2c = sorted(f for f in os.listdir("/dev") if f.startswith("i2c-")) if os.path.isdir("/dev") else []
    print(json.dumps({
        "olh": dict(svc, hubs=link_hubs() if svc["active"] else []),
        "openrgb": {"installed": bool(shutil.which("openrgb")), "devices": openrgb_devices()},
        "i2c": {"loaded": bool(i2c), "access": bool(i2c) and all(os.access("/dev/" + f, os.R_OK | os.W_OK) for f in i2c)},
        "polkit": polkit_ok(),
    }))


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "status"
    if cmd == "status":
        cmd_status()
    elif cmd == "apply":
        cmd_apply(json.loads(argv[2]))
    elif cmd == "power":
        cmd_power(argv[2] == "on", json.loads(argv[3]) if len(argv) > 3 else {})
    elif cmd == "fans":
        cmd_fans(argv[2], json.loads(argv[3]) if len(argv) > 3 else None)
    elif cmd == "curves":
        print(json.dumps(cmd_curves()))
    elif cmd == "heal":
        cmd_heal(json.loads(argv[2]))
    elif cmd == "find":
        cmd_find(argv[2], int(argv[3]))
    elif cmd == "identify":
        cmd_identify(argv[2], int(argv[3]))
    elif cmd == "lcd-image":
        cmd_lcd_image(argv[2], int(argv[3]), argv[4], json.loads(argv[5]) if len(argv) > 5 else None)
    elif cmd == "rescan":
        print(json.dumps(openrgb_devices(rescan=True)))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
