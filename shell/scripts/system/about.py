#!/usr/bin/env python3
"""Machine info for the About page: system, versions and hardware. Prints a JSON and exits.
Everything is read without root (/proc, /sys, /etc/os-release, lspci, hyprctl)."""
import json
import os
import re
import subprocess

from drive_specs import specs


def read(path, default=""):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=3).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def os_release():
    info = {}
    for line in read("/etc/os-release").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            info[k] = v.strip('"')
    return info


def size_text(n):
    for unit, div in (("TB", 1e12), ("GB", 1e9)):
        if n >= div:
            v = n / div
            return f"{v:.0f} {unit}" if v >= 100 or v == int(v) else f"{v:.1f} {unit}"
    return f"{n / 1e6:.0f} MB"


def cpu():
    text = read("/proc/cpuinfo")
    model = re.search(r"model name\s*:\s*(.+)", text)
    cores = {(m.group(1), m.group(2)) for m in re.finditer(r"physical id\s*:\s*(\d+)[\s\S]*?core id\s*:\s*(\d+)", text)}
    max_khz = read("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq")
    return {
        "model": re.sub(r"\s+\d+-Core Processor$", "", model.group(1)).strip() if model else "",
        "cores": len(cores),
        "threads": os.cpu_count() or 0,
        "maxGhz": round(int(max_khz) / 1e6, 2) if max_khz.isdigit() else 0,
    }


def gpus():
    out = []
    for line in run(["lspci", "-mm"]).splitlines():
        parts = re.findall(r'"([^"]*)"', line)
        if len(parts) >= 3 and re.search(r"VGA|3D|Display", parts[0]):
            vendor, name = parts[1], parts[2]
            name = re.sub(r"^.*\[(.+)\]$", r"\1", name)          # "AD104 [GeForce RTX 4070 Ti]" → what's in brackets
            short = "NVIDIA" if "NVIDIA" in vendor else "AMD" if "AMD" in vendor or "ATI" in vendor else "Intel" if "Intel" in vendor else vendor
            out.append({"name": f"{short} {name}", "vendor": vendor})
    driver = read("/sys/module/nvidia/version")
    for g in out:
        if g["name"].startswith("NVIDIA") and driver:
            g["driver"] = f"nvidia {driver}"
        elif g["name"].startswith("AMD"):
            g["driver"] = "amdgpu"
    return out


def memory():
    m = re.search(r"MemTotal:\s+(\d+)", read("/proc/meminfo"))
    total = int(m.group(1)) * 1024 if m else 0
    swaps = []
    for line in read("/proc/swaps").splitlines()[1:]:
        f = line.split()
        if len(f) >= 3:
            swaps.append({"name": os.path.basename(f[0]), "size": int(f[2]) * 1024})
    return {"total": total, "swaps": swaps}


def disks():
    out = []
    for dev in sorted(os.listdir("/sys/block")):
        if dev.startswith(("loop", "ram", "zram", "dm-", "sr")):
            continue
        base = f"/sys/block/{dev}"
        sectors = read(f"{base}/size", "0")
        size = int(sectors) * 512 if sectors.isdigit() else 0
        if size == 0:
            continue
        model = read(f"{base}/device/model") or dev
        kind = "NVMe" if dev.startswith("nvme") else ("HDD" if read(f"{base}/queue/rotational") == "1" else "SSD")
        out.append({"dev": dev, "model": model, "size": size, "sizeText": size_text(size), "kind": kind, **specs(dev, model, size)})
    return out


def monitors():
    try:
        data = json.loads(run(["hyprctl", "monitors", "-j"]) or "[]")
    except ValueError:
        data = []
    def label(m):
        make = re.sub(r" (Electric Company|Electronics|Corporation|Inc\.?)$", "", m.get("make", ""))
        model = m.get("model", "")
        return model if model.lower().startswith(make.lower()) else " ".join(x for x in (make, model) if x)
    return [{
        "name": m.get("name", ""),
        "model": label(m),
        "mode": f"{m.get('width')}×{m.get('height')} @ {round(m.get('refreshRate', 0))} Hz",
        "scale": m.get("scale", 1),
    } for m in data]


def first_line(cmd):
    return (run(cmd).splitlines() or [""])[0]


def versions():
    qs = re.search(r"Quickshell ([\d.]+)", first_line(["qs", "--version"]))
    hypr = re.search(r"Hyprland ([\d.]+)", first_line(["Hyprland", "--version"]))
    pkgs = run(["pacman", "-Qq"])
    return {
        "quickshell": qs.group(1) if qs else "",
        "hyprland": hypr.group(1) if hypr else "",
        "packages": len(pkgs.splitlines()) if pkgs else 0,
    }


def board():
    vendor = read("/sys/class/dmi/id/board_vendor").replace("ASUSTeK COMPUTER INC.", "ASUS")
    name = read("/sys/class/dmi/id/board_name")
    bios = read("/sys/class/dmi/id/bios_version")
    date = read("/sys/class/dmi/id/bios_date")
    return {"name": " ".join(x for x in (vendor, name) if x), "bios": " · ".join(x for x in (bios, date) if x)}


osr = os_release()
uname = os.uname()
print(json.dumps({
    "distro": osr.get("PRETTY_NAME") or osr.get("NAME", "Linux"),
    "distroId": osr.get("ID", ""),
    "logo": osr.get("LOGO", ""),
    "kernel": uname.release,
    "arch": uname.machine,
    "host": uname.nodename,
    "user": os.environ.get("USER", ""),
    "session": os.environ.get("XDG_SESSION_TYPE", ""),
    "versions": versions(),
    "board": board(),
    "cpu": cpu(),
    "gpus": gpus(),
    "memory": memory(),
    "disks": disks(),
    "monitors": monitors(),
}))
