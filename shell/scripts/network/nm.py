#!/usr/bin/env python3
"""Datos y acciones de red para Settings → Network (NetworkManager vía nmcli; Tailscale vía su CLI).

  list                      conexiones guardadas, dispositivos activos con sus detalles y Tailscale (JSON)
  scan [--rescan]           redes Wi-Fi al alcance (una por nombre, la de mejor señal)
  connect-wifi SSID [--hidden]   conecta a una red nueva; contraseña en $NM_PASSWORD (no en la línea de comandos)
  show UUID                 ajustes editables de una conexión (JSON; la contraseña no se puede leer)
  modify UUID CLAVE VALOR…  nmcli connection modify; si está activa se reactiva para aplicarlo
  up|down|delete UUID
  tailscale up|down

Todo sale en una línea JSON: {"ok": true, ...} o {"ok": false, "error": "..."}.
Solo stdlib: corre sin el venv de quickshell.
"""
import json
import os
import re
import subprocess
import sys
import time

# Interfaces que no son "redes" para el usuario: se listan aparte (Docker, puentes, loopback).
VIRTUAL_TYPES = {"loopback", "bridge", "tun", "veth", "dummy", "macvlan", "vlan"}
EDITABLE = [
    "connection.id", "connection.type", "connection.autoconnect", "connection.interface-name",
    "ipv4.method", "ipv4.addresses", "ipv4.gateway", "ipv4.dns", "ipv4.ignore-auto-dns",
    "ipv6.method", "802-11-wireless.ssid", "802-11-wireless-security.key-mgmt", "802-3-ethernet.mac-address",
    "connection.metered", "802-3-ethernet.mtu", "802-11-wireless.mtu",
    "802-3-ethernet.cloned-mac-address", "802-11-wireless.cloned-mac-address",
]
# Sin límite, un nmcli trabado (p. ej. mientras una VPN levanta su interfaz) dejaba Settings sin refrescar.
TIMEOUT = 12


def out(**data):
    print(json.dumps(data, ensure_ascii=False), flush=True)


def run(*cmd, timeout=TIMEOUT):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        raise RuntimeError(f"{cmd[0]} {cmd[1] if len(cmd) > 1 else ''} timed out") from None
    if r.returncode != 0:
        raise RuntimeError((r.stderr or r.stdout).strip() or f"{cmd[0]} exit {r.returncode}")
    return r.stdout


def terse(line):
    """Campos de `nmcli -t`: separados por ':' sin escapar (los ':' y '\\' de los valores van con '\\')."""
    fields, cur, i = [], [], 0
    while i < len(line):
        c = line[i]
        if c == "\\" and i + 1 < len(line):
            cur.append(line[i + 1])
            i += 2
            continue
        if c == ":":
            fields.append("".join(cur))
            cur = []
        else:
            cur.append(c)
        i += 1
    fields.append("".join(cur))
    return fields


def key_values(text):
    """`nmcli -t` en modo detalle (clave:valor); claves repetidas como IP4.ADDRESS[1] se juntan en lista."""
    data = {}
    for line in text.splitlines():
        if ":" not in line:
            continue
        key, value = line.split(":", 1)
        value = value.replace("\\:", ":").replace("\\\\", "\\")
        base = re.sub(r"\[\d+\]$", "", key)
        if base != key:
            data.setdefault(base, []).append(value)
        else:
            data[key] = value
    return data


def band_of(freq_mhz):
    try:
        f = float(str(freq_mhz).split()[0])
    except (ValueError, IndexError):
        return ""
    return "2.4 GHz" if f < 3000 else "5 GHz" if f < 5925 else "6 GHz"


def signal_word(dbm=None, percent=None):
    """Calidad en palabras: por dBm si se conoce (lo que usan los routers), si no por el % de NetworkManager."""
    if dbm is None:
        dbm = (percent or 0) / 2 - 100  # el % de NetworkManager es 2 × (dBm + 100)
    return "excellent" if dbm >= -55 else "good" if dbm >= -67 else "fair" if dbm >= -75 else "weak"


def iw_link(device):
    """dBm, frecuencia, ancho y velocidad real del enlace (nmcli solo da un % y la tasa anunciada)."""
    try:
        text = run("iw", "dev", device, "link", timeout=5)
    except (RuntimeError, FileNotFoundError):
        return {}
    info = {}
    if m := re.search(r"signal:\s*(-?\d+)\s*dBm", text):
        info["dbm"] = int(m.group(1))
    if m := re.search(r"freq:\s*([\d.]+)", text):
        info["freqMhz"] = float(m.group(1))
    # La tasa de cada sentido cambia a cada rato: se muestra la mayor de las dos.
    rates = re.findall(r"[rt]x bitrate:\s*([\d.]+)\s*MBit/s(.*)", text)
    if rates:
        speed, extra = max(rates, key=lambda r: float(r[0]))
        # Sin tráfico el enlace baja a la tasa mínima (6 Mb/s): no es la velocidad real de la conexión.
        info["linkSpeed"] = f"{float(speed):.0f} Mb/s" if float(speed) > 6 else ""
        info["idle"] = float(speed) <= 6
        flags = " ".join(r[1] for r in rates)
        if w := re.search(r"(\d+)MHz", flags):
            info["width"] = f"{w.group(1)} MHz"
        info["standard"] = ("Wi-Fi 7" if "EHT" in flags else "Wi-Fi 6" if "HE-" in flags
                            else "Wi-Fi 5" if "VHT" in flags else "Wi-Fi 4" if "MCS" in flags else "")
    return info


def device_details(device, dev_type):
    info = key_values(run("nmcli", "-t", "-f", "GENERAL.HWADDR,GENERAL.MTU,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS",
                          "device", "show", device))
    details = {
        "mac": info.get("GENERAL.HWADDR", ""),
        "mtu": info.get("GENERAL.MTU", ""),
        "ipv4": info.get("IP4.ADDRESS", []),
        "gateway": info.get("IP4.GATEWAY", ""),
        "dns": info.get("IP4.DNS", []),
        "ipv6": [a for a in info.get("IP6.ADDRESS", []) if not a.lower().startswith("fe80")],
    }
    if dev_type == "ethernet":
        try:
            with open(f"/sys/class/net/{device}/speed") as f:
                speed = int(f.read().strip())
            details["speed"] = f"{speed} Mb/s" if speed > 0 else ""
        except (OSError, ValueError):
            details["speed"] = ""
    elif dev_type == "wifi":
        for line in run("nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,RATE,SECURITY,CHAN,FREQ", "device", "wifi", "list",
                        "ifname", device, "--rescan", "no").splitlines():
            f = terse(line)
            if f[0] == "*":
                details.update(ssid=f[1], signal=int(f[2] or 0), rate=f[3], security=f[4] or "—",
                               channel=f[5], frequency=f[6], band=band_of(f[6]))
                break
        link = iw_link(device)
        details.update({k: v for k, v in link.items() if k != "freqMhz"})
        if "freqMhz" in link:
            details["band"] = band_of(link["freqMhz"])
        details["quality"] = signal_word(link.get("dbm"), details.get("signal"))
    return details


def tailscale_status():
    try:
        data = json.loads(run("tailscale", "status", "--json", timeout=5))
    except (RuntimeError, FileNotFoundError, json.JSONDecodeError):
        return {"installed": False}
    me = data.get("Self") or {}
    return {
        "installed": True,
        "state": data.get("BackendState", ""),
        "ip": (me.get("TailscaleIPs") or [""])[0],
        "hostname": me.get("HostName", ""),
        "tailnet": (data.get("CurrentTailnet") or {}).get("Name", ""),
    }


def cmd_list(_args):
    connections = []
    for line in run("nmcli", "-t", "-f", "NAME,UUID,TYPE,DEVICE,ACTIVE,AUTOCONNECT,TIMESTAMP",
                    "connection", "show").splitlines():
        name, uuid, ctype, device, active, auto, stamp = terse(line)
        kind = {"802-11-wireless": "wifi", "802-3-ethernet": "ethernet"}.get(ctype, ctype)
        connections.append({
            "name": name, "uuid": uuid, "type": kind, "device": device, "active": active == "yes",
            "autoconnect": auto == "yes", "lastUsed": int(stamp or 0),
            "virtual": kind in VIRTUAL_TYPES or device.startswith(("docker", "br-", "veth")),
        })
    active = []
    for line in run("nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status").splitlines():
        device, dev_type, state, connection = terse(line)
        if dev_type in ("wifi", "ethernet") and state.startswith("connected"):
            uuid = next((c["uuid"] for c in connections if c["device"] == device and c["active"]), "")
            active.append(dict(device=device, type=dev_type, connection=connection, uuid=uuid,
                               **device_details(device, dev_type)))
    radio = run("nmcli", "-t", "radio", "wifi").strip() == "enabled"
    connections.sort(key=lambda c: (not c["active"], c["virtual"], -c["lastUsed"], c["name"].lower()))
    out(ok=True, connections=connections, active=active, wifiEnabled=radio, tailscale=tailscale_status())


def signal_icon(signal):
    return ("signal_wifi_0_bar", "network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar",
            "signal_wifi_4_bar")[min(4, max(0, (signal + 10) // 22))]


def last_scans():
    """LastScan (ms desde el arranque) de cada placa Wi-Fi, por ruta D-Bus."""
    scans = {}
    for line in run("nmcli", "-t", "-f", "DEVICE,TYPE", "device").splitlines():
        device, dtype = terse(line)[:2]
        if dtype != "wifi":
            continue
        try:
            path = run("nmcli", "-g", "GENERAL.DBUS-PATH", "device", "show", device).strip()
            value = run("busctl", "get-property", "org.freedesktop.NetworkManager", path,
                        "org.freedesktop.NetworkManager.Device.Wireless", "LastScan")
            scans[path] = value.split()[-1]
        except (RuntimeError, IndexError):
            pass
    return scans


def rescan():
    """`nmcli device wifi rescan` vuelve al instante y NetworkManager escanea por detrás (o lo ignora si
    escaneó hace poco): se espera a que termine un escaneo nuevo, como mucho 5 s, para no mostrar la lista vieja."""
    try:
        before = last_scans()
    except RuntimeError:
        before = {}
    try:
        run("nmcli", "device", "wifi", "rescan", timeout=15)
    except RuntimeError:
        return  # "scanning not allowed" si se pidió hace poco: se usa la lista que haya
    deadline = time.monotonic() + 5
    while before and time.monotonic() < deadline:
        time.sleep(0.25)
        try:
            if last_scans() != before:
                return
        except RuntimeError:
            return


def cmd_scan(args):
    if "--rescan" in args:
        rescan()
    saved = {}
    for line in run("nmcli", "-t", "-f", "UUID,TYPE", "connection", "show").splitlines():
        uuid, ctype = terse(line)
        if ctype == "802-11-wireless":
            ssid = run("nmcli", "-g", "802-11-wireless.ssid", "connection", "show", uuid).strip()
            saved.setdefault(ssid, uuid)
    networks = {}
    for line in run("nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY,FREQ", "device", "wifi", "list",
                    "--rescan", "no").splitlines():
        in_use, ssid, signal, security, freq = terse(line)
        if not ssid:
            continue
        signal = int(signal or 0)
        old = networks.get(ssid)
        if old and old["signal"] >= signal and not in_use.strip():
            continue
        networks[ssid] = {
            "ssid": ssid, "signal": signal, "icon": signal_icon(signal), "quality": signal_word(percent=signal),
            "band": band_of(freq),
            "secure": bool(security.strip()) and security.strip() != "--", "security": security.strip(),
            "active": in_use.strip() == "*" or bool(old and old["active"]), "saved": saved.get(ssid, ""),
        }
    out(ok=True, networks=sorted(networks.values(), key=lambda n: (not n["active"], not n["saved"], -n["signal"])))


def cmd_connect_wifi(args):
    ssid = args[0]
    cmd = ["nmcli", "device", "wifi", "connect", ssid]
    password = os.environ.get("NM_PASSWORD", "")
    if password:
        cmd += ["password", password]
    if "--hidden" in args:
        cmd += ["hidden", "yes"]
    try:
        run(*cmd, timeout=45)
    except RuntimeError as e:
        msg = str(e)
        if "Secrets were required" in msg or "802-1X" in msg or "psk" in msg.lower():
            msg = "Wrong password, or the network needs one"
        elif "No network with SSID" in msg:
            msg = f'Network "{ssid}" not found'
        raise RuntimeError(msg) from None
    out(ok=True)


def cmd_show(args):
    data = key_values(run("nmcli", "-t", "connection", "show", args[0]))
    settings = {k: data.get(k, "") for k in EDITABLE}
    out(ok=True, uuid=args[0], settings=settings)


def is_active(uuid):
    return any(terse(l)[0] == uuid for l in run("nmcli", "-t", "-f", "UUID", "connection", "show", "--active").splitlines())


def cmd_modify(args):
    uuid, pairs = args[0], args[1:]
    if not pairs or len(pairs) % 2:
        raise RuntimeError("modify needs KEY VALUE pairs")
    run("nmcli", "connection", "modify", uuid, *pairs)
    reapplied = False
    if is_active(uuid):
        run("nmcli", "connection", "up", uuid)
        reapplied = True
    out(ok=True, reapplied=reapplied)


def cmd_simple(action):
    def handler(args):
        run("nmcli", "connection", action, args[0])
        out(ok=True)
    return handler


def cmd_tailscale(args):
    if args[0] not in ("up", "down"):
        raise RuntimeError("tailscale up|down")
    try:
        run("tailscale", args[0])
    except RuntimeError as e:
        msg = str(e)
        if "access denied" in msg.lower() or "operator" in msg.lower():
            msg = f"Tailscale needs permission once: sudo tailscale set --operator={os.environ.get('USER', '$USER')}"
        raise RuntimeError(msg) from None
    out(ok=True)


def main():
    commands = {"list": cmd_list, "scan": cmd_scan, "connect-wifi": cmd_connect_wifi, "show": cmd_show, "modify": cmd_modify, "up": cmd_simple("up"),
                "down": cmd_simple("down"), "delete": cmd_simple("delete"), "tailscale": cmd_tailscale}
    if len(sys.argv) < 2 or sys.argv[1] not in commands or (sys.argv[1] not in ("list", "scan") and len(sys.argv) < 3):
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    try:
        commands[sys.argv[1]](sys.argv[2:])
    except (RuntimeError, FileNotFoundError) as e:
        out(ok=False, error=str(e)[:400])
        sys.exit(1)


if __name__ == "__main__":
    main()
