#!/usr/bin/env python3
"""Samples for Settings → System monitor: one JSON line per second on stdout.

The page launches it only while open (it stops when closed). Reads /proc and sysfs; the NVIDIA GPU
goes through a single nvidia-smi that repeats the query every second (starting it each time cost ~40 ms). Processes (grouped by app) every 3 s.
Stdlib only.
"""
import json
import os
import re
import subprocess
import sys
import threading
import time

CLK = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
NCPU = os.cpu_count() or 1
UID = os.getuid()


def read(path, default=""):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return default


def num(path, default=0):
    try:
        return float(read(path).strip() or default)
    except ValueError:
        return default


def hwmon(name):
    for h in sorted(os.listdir("/sys/class/hwmon")):
        if read(f"/sys/class/hwmon/{h}/name").strip() == name:
            return f"/sys/class/hwmon/{h}"
    return ""


# ---------- static (once) ----------
def cpu_model():
    m = re.search(r"^model name\s*:\s*(.+)$", read("/proc/cpuinfo"), re.M)
    name = m.group(1).strip() if m else "CPU"
    return re.sub(r"\s+\d+-Core Processor$|\s+Processor$|\(R\)|\(TM\)", "", name).strip()


def ram_modules():
    """RAM modules from the DMI table udev already read (no root): type, configured speed and the module's base.
    Configured > base = EXPO/XMP profile active (the base is JEDEC, e.g. DDR5-4800)."""
    try:
        props = subprocess.run(["udevadm", "info", "-q", "property", "-p", "/devices/virtual/dmi/id"],
                               capture_output=True, text=True, timeout=3).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    dev = {}
    for m in re.finditer(r"^MEMORY_DEVICE_(\d+)_(\w+)=(.*)$", props, re.M):
        dev.setdefault(m.group(1), {})[m.group(2)] = m.group(3)
    mods = [d for d in dev.values() if d.get("SIZE", "0").isdigit() and int(d.get("SIZE", "0")) > 0]
    if not mods:
        return None
    speed = lambda d, k: int(d[k]) if d.get(k, "").isdigit() else 0
    first = mods[0]
    return {"count": len(mods), "size": int(first["SIZE"]), "type": first.get("TYPE", ""),
            "speed": max(speed(d, "CONFIGURED_SPEED_MTS") for d in mods), "base": max(speed(d, "SPEED_MTS") for d in mods),
            "profile": "EXPO" if "AuthenticAMD" in read("/proc/cpuinfo") else "XMP"}


CPU_TEMP = next((h for h in (hwmon("k10temp"), hwmon("zenpower"), hwmon("coretemp")) if h), "")
# Sensor of each DDR5 module (spd5118 driver)
RAM_TEMPS = [f"/sys/class/hwmon/{h}" for h in sorted(os.listdir("/sys/class/hwmon")) if read(f"/sys/class/hwmon/{h}/name").strip() == "spd5118"]


def find_amd():
    for card in sorted(os.listdir("/sys/class/drm")):
        if not re.fullmatch(r"card\d+", card):
            continue
        dev = f"/sys/class/drm/{card}/device"
        if os.path.basename(os.path.realpath(f"{dev}/driver")) != "amdgpu":
            continue
        slot = re.search(r"PCI_SLOT_NAME=(\S+)", read(f"{dev}/uevent"))
        name = "AMD GPU"
        if slot:
            try:
                out = subprocess.run(["lspci", "-mm", "-s", slot.group(1)], capture_output=True, text=True, timeout=3).stdout
                fields = re.findall(r'"([^"]*)"', out)
                if len(fields) >= 3:
                    br = re.search(r"\[([^\]]+)\]", fields[2])
                    name = br.group(1) if br else fields[2]
            except (OSError, subprocess.SubprocessError):
                pass
        hw = next((f"{dev}/hwmon/{h}" for h in os.listdir(f"{dev}/hwmon")), "") if os.path.isdir(f"{dev}/hwmon") else ""
        outputs = sum(1 for c in os.listdir("/sys/class/drm") if c.startswith(card + "-")
                      and read(f"/sys/class/drm/{c}/status").strip() == "connected")
        return {"card": card, "dev": dev, "hw": hw, "name": name, "outputs": outputs}
    return None


AMD = find_amd()
HAS_NVIDIA = subprocess.run(["sh", "-c", "command -v nvidia-smi"], capture_output=True).returncode == 0


def nvme_disks():
    out = []
    for d in sorted(os.listdir("/sys/block")):
        if not (d.startswith("nvme") or d.startswith("sd")):
            continue
        dev = f"/sys/block/{d}/device"
        hw = ""
        if os.path.isdir(dev):
            hw = next((f"{dev}/{h}" for h in os.listdir(dev) if h.startswith("hwmon")), "")
        out.append({"dev": d, "model": read(f"{dev}/model").strip() or d, "size": num(f"/sys/block/{d}/size") * 512, "hw": hw})
    return out


DISKS = nvme_disks()


# ---------- samples ----------
prev = {}


def rate(key, value, dt):
    old = prev.get(key)
    prev[key] = value
    return max(0.0, (value - old) / dt) if old is not None and dt > 0 else 0.0


def cpu_sample(dt):
    lines = read("/proc/stat").splitlines()
    cores, total = [], 0.0
    sys_share = 0.0
    for line in lines:
        if not line.startswith("cpu"):
            break
        f = line.split()
        v = list(map(float, f[1:]))
        idle = v[3] + (v[4] if len(v) > 4 else 0)
        tot = sum(v[:8])
        old = prev.get(f[0])
        prev[f[0]] = (idle, tot, v[2])
        use = sys_ = 0.0
        if old and tot > old[1]:
            use = 1 - (idle - old[0]) / (tot - old[1])
            sys_ = (v[2] - old[2]) / (tot - old[1])
        if f[0] == "cpu":
            total, sys_share = use, sys_
        else:
            cores.append(round(max(0, use) * 100, 1))
    freqs = [num(f"/sys/devices/system/cpu/cpu{i}/cpufreq/scaling_cur_freq") for i in range(len(cores))]
    freqs = [f for f in freqs if f > 0]
    load = read("/proc/loadavg").split()
    return {
        "total": round(max(0, total) * 100, 1), "system": round(max(0, sys_share) * 100, 1), "cores": cores,
        "freq": round(sum(freqs) / len(freqs) / 1e6, 2) if freqs else 0,
        "temp": round(num(f"{CPU_TEMP}/temp1_input") / 1000, 1) if CPU_TEMP else None,
        "load": [float(x) for x in load[:3]] if load else [0, 0, 0],
        "threads": int(load[3].split("/")[1]) if len(load) > 3 else 0,
        "procs": sum(1 for p in os.listdir("/proc") if p.isdigit()),
        "uptime": float(read("/proc/uptime").split()[0] or 0),
        "governor": read("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor").strip(),
        "epp": read("/sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference").strip(),
    }


def mem_sample(dt):
    m = {k: float(v.split()[0]) * 1024 for k, v in (l.split(":", 1) for l in read("/proc/meminfo").splitlines() if ":" in l)}
    total, avail, free, shmem = m.get("MemTotal", 0), m.get("MemAvailable", 0), m.get("MemFree", 0), m.get("Shmem", 0)
    used = total - avail
    apps = max(0, used - shmem)
    zram = []
    for d in sorted(os.listdir("/sys/block")):
        if d.startswith("zram"):
            st = read(f"/sys/block/{d}/mm_stat").split()
            algo = re.search(r"\[(\w+)\]", read(f"/sys/block/{d}/comp_algorithm"))
            if len(st) >= 3:
                zram.append({"name": d, "algo": algo.group(1) if algo else "", "disksize": num(f"/sys/block/{d}/disksize"),
                             "orig": float(st[0]), "compr": float(st[1]), "memUsed": float(st[2])})
    swaps = []
    for line in read("/proc/swaps").splitlines()[1:]:
        f = line.split()
        if len(f) >= 5:
            swaps.append({"name": os.path.basename(f[0]), "size": float(f[2]) * 1024, "used": float(f[3]) * 1024,
                          "prio": int(f[4]), "zram": "zram" in f[0]})
    vm = dict(l.split() for l in read("/proc/vmstat").splitlines() if l.startswith(("pswpin ", "pswpout ")))
    return {
        "total": total, "used": used, "apps": apps, "shared": shmem, "cache": max(0, avail - free), "free": free,
        "zram": zram, "swaps": swaps,
        "temp": max((num(f"{h}/temp1_input") / 1000 for h in RAM_TEMPS), default=0),
        "swapIn": rate("pswpin", float(vm.get("pswpin", 0)) * PAGE, dt),
        "swapOut": rate("pswpout", float(vm.get("pswpout", 0)) * PAGE, dt),
    }


nvidia_line = ""


def nvidia_watch():
    # If this script dies, nvidia-smi stops by itself on the next write (SIGPIPE)
    global nvidia_line
    q = "name,driver_version,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,power.limit,clocks.gr,clocks.mem,fan.speed"
    try:
        smi = subprocess.Popen(["nvidia-smi", f"--query-gpu={q}", "--format=csv,noheader,nounits", "-lms", "1000"],
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    except OSError:
        return
    for line in smi.stdout:
        nvidia_line = line


def nvidia_sample():
    if not nvidia_line:
        return None
    f = [x.strip() for x in nvidia_line.split(",")]
    if len(f) < 11:
        return None

    def n(x):
        try:
            return float(x)
        except ValueError:
            return None
    return {"id": "nvidia", "vendor": "nvidia", "name": re.sub(r"^NVIDIA\s+(GeForce\s+)?", "", f[0]), "fullName": f[0], "driver": f[1],
            "util": n(f[2]), "vramUsed": (n(f[3]) or 0) * 1048576, "vramTotal": (n(f[4]) or 0) * 1048576, "temp": n(f[5]),
            "power": n(f[6]), "powerLimit": n(f[7]), "clockCore": n(f[8]), "clockMem": n(f[9]), "fan": n(f[10])}


def amd_sample():
    if not AMD:
        return None
    dev, hw = AMD["dev"], AMD["hw"]
    power = num(f"{hw}/power1_average") or num(f"{hw}/power1_input")
    return {"id": "amd", "vendor": "amdgpu", "name": AMD["name"], "fullName": AMD["name"], "driver": "",
            "util": num(f"{dev}/gpu_busy_percent"), "vramUsed": num(f"{dev}/mem_info_vram_used"), "vramTotal": num(f"{dev}/mem_info_vram_total"),
            "temp": num(f"{hw}/temp1_input") / 1000 if hw else None, "power": power / 1e6 if power else None, "powerLimit": None,
            "clockCore": None, "clockMem": None, "fan": None, "outputs": AMD["outputs"]}


df_cache = {"t": 0, "rows": []}


def parent_disk(part):
    """nvme1n1p2 → nvme1n1, sda3 → sda (through sysfs, not by name)."""
    link = os.path.realpath(f"/sys/class/block/{part}")
    up = os.path.basename(os.path.dirname(link))
    return up if os.path.exists(f"/sys/block/{up}") else part


def btrfs_members(part):
    """Partitions of the same btrfs as `part` (a volume can span several disks)."""
    base = "/sys/fs/btrfs"
    try:
        for fsid in os.listdir(base):
            devs = os.listdir(f"{base}/{fsid}/devices") if os.path.isdir(f"{base}/{fsid}/devices") else []
            if part in devs:
                return sorted(devs), read(f"{base}/{fsid}/label").strip()
    except OSError:
        pass
    return [part], ""


def volumes():
    """One record per mounted filesystem: real volume size and usage, with its disks."""
    if time.time() - df_cache["t"] > 10:
        try:
            out = subprocess.run(["df", "-B1", "--output=source,fstype,size,used,target"], capture_output=True, text=True, timeout=5).stdout
            df_cache["rows"] = [l.split(None, 4) for l in out.splitlines()[1:] if l.startswith("/dev/")]
        except (OSError, subprocess.SubprocessError):
            pass
        df_cache["t"] = time.time()
    vols = {}
    for src, fstype, size, used, target in df_cache["rows"]:
        part = os.path.basename(os.path.realpath(src))
        v = vols.get(part)
        if not v:
            members, label = btrfs_members(part) if fstype == "btrfs" else ([part], "")
            v = vols[part] = {"name": label or part, "fs": fstype, "size": float(size), "used": float(used), "mounts": [],
                              "parts": members, "drives": sorted({parent_disk(m) for m in members})}
        v["mounts"].append(target)
    out = list(vols.values())
    for v in out:
        v["mounts"] = sorted(set(v["mounts"]), key=len)[:3]
    return sorted(out, key=lambda v: -v["size"])


fs_cache = {"t": 0, "by_disk": {}}


def disk_filesystems():
    """disk → filesystems of its partitions (lsblk, no root); used to mark the Windows disk."""
    if time.time() - fs_cache["t"] > 30:
        try:
            out = subprocess.run(["lsblk", "-J", "-o", "NAME,FSTYPE"], capture_output=True, text=True, timeout=5).stdout
            fs_cache["by_disk"] = {d["name"]: sorted({c["fstype"] for c in d.get("children", []) if c.get("fstype")})
                                   for d in json.loads(out).get("blockdevices", [])}
        except (OSError, subprocess.SubprocessError, ValueError):
            pass
        fs_cache["t"] = time.time()
    return fs_cache["by_disk"]


def disk_sample(dt):
    vols = volumes()
    fss = disk_filesystems()
    swaps = [os.path.basename(l.split()[0]) for l in read("/proc/swaps").splitlines()[1:] if l.startswith("/dev/")]
    stats = {}
    for line in read("/proc/diskstats").splitlines():
        f = line.split()
        if len(f) > 9:
            stats[f[2]] = (float(f[5]) * 512, float(f[9]) * 512)
    out = []
    for d in DISKS:
        mine = [v for v in vols if d["dev"] in v["drives"]]
        # Per-disk usage is only known if the volume is on a single disk (btrfs doesn't give it per disk without root)
        used = sum(v["used"] for v in mine if len(v["drives"]) == 1)
        shared = next((v["name"] for v in mine if len(v["drives"]) > 1), "")
        mounts = [m for v in mine for m in v["mounts"]] + ["swap" for p in swaps if parent_disk(p) == d["dev"]]
        r, w = stats.get(d["dev"], (0, 0))
        out.append({"dev": d["dev"], "model": d["model"], "size": d["size"], "used": used, "volume": shared, "fs": fss.get(d["dev"], []),
                    "swap": [p for p in swaps if parent_disk(p) == d["dev"]],
                    "mounts": sorted(set(mounts), key=lambda m: (m == "swap", len(m)))[:4],
                    "temp": round(num(f"{d['hw']}/temp1_input") / 1000, 1) if d["hw"] else None,
                    "read": rate("r" + d["dev"], r, dt), "write": rate("w" + d["dev"], w, dt)})
    return out, vols


def net_sample(dt):
    route = read("/proc/net/route").splitlines()[1:]
    iface = next((l.split()[0] for l in route if l.split()[1] == "00000000"), "")
    rx = tx = 0.0
    ifaces = []
    for l in read("/proc/net/dev").splitlines()[2:]:
        name, rest = l.split(":", 1)
        name = name.strip()
        if name == "lo":
            continue
        f = rest.split()
        rx += float(f[0])
        tx += float(f[8])
        if read(f"/sys/class/net/{name}/operstate").strip() in ("up", "unknown") and not name.startswith(("veth", "br-")):
            ifaces.append(name)
    ip = ""
    try:
        out = subprocess.run(["ip", "-4", "-o", "addr", "show", iface], capture_output=True, text=True, timeout=2).stdout if iface else ""
        m = re.search(r"inet (\S+)", out)
        ip = m.group(1) if m else ""
    except (OSError, subprocess.SubprocessError):
        pass
    speed = num(f"/sys/class/net/{iface}/speed") if iface else 0
    return {"iface": iface, "speed": speed if speed > 0 else None, "ip": ip, "ifaces": ifaces,
            "down": rate("rx", rx, dt), "up": rate("tx", tx, dt), "rxTotal": rx, "txTotal": tx}


# ---------- processes ----------
ROOT_COMMS = {"systemd", "Hyprland", "start-hyprland", "uwsm", "greetd", "init"}
SHELLS = {"sh", "bash", "dash", "fish", "zsh"}


def proc_sample(dt):
    procs = {}
    for p in os.listdir("/proc"):
        if not p.isdigit():
            continue
        stat = read(f"/proc/{p}/stat")
        if not stat:
            continue
        r = stat.rfind(")")
        comm = stat[stat.find("(") + 1:r]
        f = stat[r + 2:].split()
        ppid = int(f[1])
        if ppid == 2 or p == "2":
            continue                          # kernel threads
        ticks = float(f[11]) + float(f[12])
        procs[int(p)] = {"comm": comm, "ppid": ppid, "ticks": ticks}
    gpu = {}
    if HAS_NVIDIA:
        try:
            out = subprocess.run(["nvidia-smi", "pmon", "-c", "1", "-s", "u"], capture_output=True, text=True, timeout=3).stdout
            for line in out.splitlines():
                f = line.split()
                if line.startswith("#") or len(f) < 4:
                    continue
                try:
                    gpu[int(f[1])] = gpu.get(int(f[1]), 0) + float(f[3])
                except ValueError:
                    pass
        except (OSError, subprocess.SubprocessError):
            pass

    def is_root(pid):
        if pid in (0, 1):
            return True
        p = procs.get(pid)
        if not p:
            return True
        if p["comm"] in ROOT_COMMS:
            return True
        # exec-once wrappers (sh -c …) hanging off the session
        return p["comm"] in SHELLS and is_root(p["ppid"]) and procs.get(p["ppid"], {}).get("comm") in ROOT_COMMS

    def app_of(pid):
        seen = 0
        while seen < 64:
            p = procs.get(pid)
            if not p or is_root(p["ppid"]):
                return pid
            pid = p["ppid"]
            seen += 1
        return pid

    rows = []
    for pid, p in procs.items():
        cpu = rate(f"t{pid}", p["ticks"], dt) / CLK / NCPU * 100
        mem = 0.0
        roll = read(f"/proc/{pid}/smaps_rollup")
        m = re.search(r"^Pss:\s+(\d+)", roll, re.M)
        if m:
            mem = float(m.group(1)) * 1024
        else:
            statm = read(f"/proc/{pid}/statm").split()
            mem = float(statm[1]) * PAGE if len(statm) > 1 else 0
        io = read(f"/proc/{pid}/io")
        disk = None
        if io:
            rb = re.search(r"^read_bytes:\s+(\d+)", io, re.M)
            wb = re.search(r"^write_bytes:\s+(\d+)", io, re.M)
            if rb and wb:
                disk = rate(f"io{pid}", float(rb.group(1)) + float(wb.group(1)), dt)
        rows.append({"pid": pid, "name": p["comm"], "app": app_of(pid), "cpu": round(cpu, 1), "mem": mem,
                     "gpu": gpu.get(pid), "disk": disk})
    # Drop counters of processes that no longer exist
    alive = {f"t{r['pid']}" for r in rows} | {f"io{r['pid']}" for r in rows}
    for k in [k for k in prev if (k.startswith("t") or k.startswith("io")) and k[-1].isdigit() and k not in alive]:
        del prev[k]
    apps = {}
    for r in rows:
        a = apps.setdefault(r["app"], {"name": procs.get(r["app"], {}).get("comm", r["name"]), "pids": [], "cpu": 0.0, "mem": 0.0, "gpu": None, "disk": None})
        a["pids"].append(r["pid"])
        a["cpu"] += r["cpu"]
        a["mem"] += r["mem"]
        if r["gpu"] is not None:
            a["gpu"] = (a["gpu"] or 0) + r["gpu"]
        if r["disk"] is not None:
            a["disk"] = (a["disk"] or 0) + r["disk"]
    for a in apps.values():
        a["cpu"] = round(a["cpu"], 1)
    return {"apps": list(apps.values()), "all": rows}


def main():
    if HAS_NVIDIA:
        threading.Thread(target=nvidia_watch, daemon=True).start()
        time.sleep(0.15)   # so the first sample already has the GPU
    last = time.time()
    n = 0
    proc_last = last
    while True:
        now = time.time()
        dt = now - last
        last = now
        gpus = [g for g in (nvidia_sample(), amd_sample()) if g]
        disks, vols = disk_sample(dt)
        out = {"t": now, "cpu": cpu_sample(dt), "mem": mem_sample(dt), "gpus": gpus, "disks": disks, "volumes": vols, "net": net_sample(dt)}
        if n % 3 == 0:
            out["procs"] = proc_sample(now - proc_last if n else 0)
            proc_last = now
        if n == 0:
            out["cpu"]["model"] = cpu_model()
            out["cpu"]["nthreads"] = NCPU
            out["mem"]["modules"] = ram_modules()
        print(json.dumps(out, separators=(",", ":")), flush=True)
        n += 1
        time.sleep(max(0.05, 1 - (time.time() - now)))


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
