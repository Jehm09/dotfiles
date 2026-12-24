#!/usr/bin/env python3
"""Boot time for Settings → Performance → Startup.

  info                    (user) JSON: phases of the last boot, slowest services, recent boots,
                          boot menu timeout (Limine or GRUB), Docker at boot and the swap wait (and whether
                          the cause is a slow USB audio device)
  boot-timeout N          (root) menu timeout: Limine (timeout: in limine.conf, re-registered and re-signed with
                          limine-refresh) or GRUB (GRUB_TIMEOUT in /etc/default/grub and regenerates grub.cfg)
  docker on-demand|boot   (root) Docker on first use (docker.socket) or at boot
  audio-fix on|off        (root) the board's USB audio skips the format probe on connect (it took ~5.4 s and
                          held up disk detection with it, swap included)
"""
import glob, json, os, re, subprocess, sys

GRUB = "/etc/default/grub"
# limine.conf of the manager and of the fallback copy (EFI/BOOT); limine-refresh registers its hash and signs it (Secure Boot)
LIMINE_CONFS = ("/boot/EFI/limine/limine.conf", "/boot/EFI/BOOT/limine.conf")
LIMINE_REFRESH = "/usr/local/sbin/limine-refresh"
# USB audio that slows boot: on connect, snd-usb-audio sets the rate of each format (~80 ms each) and
# disk detection waits until it's done. The ALC4080 on the ASUS board has ~60: 5.4 s → 1.0 s with
# QUIRK_FLAG_SKIP_IFACE_SETUP (0x4000000), which defers that probe until playback starts.
SLOW_AUDIO = {("0b05", "1b9b"): "the board's audio (ASUS ALC4080)"}
AUDIO_CONF = "/etc/modprobe.d/shell-usb-audio.conf"
AUDIO_TEXT = ("# Settings → Performance → Startup: the board's USB audio (ASUS ALC4080) took ~5.4 s to connect and\n"
              "# held up disk detection. 0x4000000 = QUIRK_FLAG_SKIP_IFACE_SETUP\n"
              "options snd_usb_audio vid=0x0b05 pid=0x1b9b quirk_flags=0x4000000\n")
# Earlier tests (the webcam wasn't the cause): deleted when the fix changes
OLD_AUDIO_CONFS = ("/etc/modprobe.d/shell-webcam-audio.conf", "/etc/modprobe.d/shell-board-audio-test.conf")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "shell", "boot-times.json")
PHASES = ("firmware", "loader", "kernel", "initrd", "userspace")


def out(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


def secs(text):
    """'1min 2.345s' / '836ms' / '14.789s' → segundos"""
    total = 0.0
    for n, unit in re.findall(r"([\d.]+)\s*(min|ms|s|h)\b", text):
        total += float(n) * {"h": 3600, "min": 60, "s": 1, "ms": 0.001}[unit]
    return total


def phases():
    line = out(["systemd-analyze", "time"]).splitlines()
    line = line[0] if line else ""
    return {name: round(secs(val), 2) for val, name in re.findall(r"([\dminsh. ]+?)\s*\((\w+)\)", line) if name in PHASES}


def monotonic(unit, prop):
    v = out(["systemctl", "show", "-p", prop, "--value", unit]).strip()
    return int(v) / 1e6 if v.isdigit() else 0


def slowest(limit=6):
    """Boot services (not timer ones or those started after reaching the desktop)"""
    finish = out(["systemctl", "show", "-p", "FinishTimestampMonotonic", "--value"]).strip()
    finish = int(finish) / 1e6 if finish.isdigit() else 0
    timers = set(re.findall(r"(\S+\.service)", out(["systemctl", "list-timers", "--all", "--no-legend"])))
    items, later = [], []
    for line in out(["systemd-analyze", "blame", "--no-pager"]).splitlines():
        m = re.match(r"\s*(.+?)\s+(\S+\.service)$", line)
        if not m:
            continue
        unit, t = m.group(2), secs(m.group(1))
        started = monotonic(unit, "InactiveExitTimestampMonotonic")
        entry = {"unit": unit.removesuffix(".service"), "ms": round(t * 1000)}
        if unit in timers or (finish and started > finish):
            later.append(entry)
        elif len(items) < limit:
            items.append(entry)
        if len(items) >= limit and len(later) >= 3:
            break
    return items, [l for l in later if l["ms"] >= 5000][:3]


def journal_time(pattern):
    for line in out(["journalctl", "-b", "-o", "short-monotonic", "--no-pager", "-g", pattern]).splitlines():
        m = re.match(r"\[\s*([\d.]+)\]", line)
        if m:
            return float(m.group(1))
    return None


def swap_wait():
    """When disk swap was activated (seconds since boot) and whether it came right after a slow USB audio device"""
    chain = out(["systemd-analyze", "critical-chain", "swap.target", "--no-pager"])
    m = re.search(r"\.swap @([\dminsh.]+)", chain)
    if not m:
        return None
    wait = secs(m.group(1))
    swap_at, audio_at = journal_time("Activating swap /dev/"), journal_time("registered new interface driver snd-usb-audio")
    slow = next((SLOW_AUDIO[k] for k in ((open(f"{d}/idVendor").read().strip(), open(f"{d}/idProduct").read().strip())
                                         for d in glob.glob("/sys/bus/usb/devices/*") if os.path.exists(f"{d}/idVendor"))
                 if k in SLOW_AUDIO), "")
    dev = re.search(r"└─(dev-\S+)\.device", chain)
    return {"wait": round(wait, 1), "device": dev.group(1).replace("dev-", "/dev/") if dev else "",
            "audio": slow if swap_at is not None and audio_at is not None and 0 <= swap_at - audio_at < 0.5 else "",
            "fixed": os.path.exists(AUDIO_CONF)}


def history(total):
    """Last 10 boots { boot_id: total }"""
    boot = open("/proc/sys/kernel/random/boot_id").read().strip()
    try:
        data = json.load(open(STATE))
    except (OSError, ValueError):
        data = []
    if total and not any(d["id"] == boot for d in data):
        data = (data + [{"id": boot, "total": total}])[-10:]
        os.makedirs(os.path.dirname(STATE), exist_ok=True)
        with open(STATE, "w") as f:
            json.dump(data, f)
    return [d["total"] for d in data]


def limine_confs():
    return [c for c in LIMINE_CONFS if os.path.exists(c)]


def boot_menu():
    """(manager name, timeout seconds) or (None, None) if there's none we know how to change"""
    for name, files, pattern in (("Limine", limine_confs(), r"^timeout:\s*(\d+)\s*$"),
                                 ("GRUB", [GRUB] if os.path.exists(GRUB) else [], r"^GRUB_TIMEOUT=['\"]?(\d+)")):
        if files:
            m = re.search(pattern, open(files[0]).read(), re.M)
            return name, int(m.group(1)) if m else None
    return None, None


def cmd_info():
    ph = phases()
    total = round(sum(ph.values()), 1)
    items, later = slowest()
    loader, timeout = boot_menu()
    with open("/proc/stat") as f:
        btime = next(int(l.split()[1]) for l in f if l.startswith("btime"))
    print(json.dumps({
        "phases": ph, "total": total, "bootedAt": btime * 1000, "history": history(total),
        "slowest": items, "later": later,
        "bootLoader": loader, "bootTimeout": timeout,
        "dockerAtBoot": out(["systemctl", "is-enabled", "docker.service"]).strip() == "enabled",
        "dockerMs": next((i["ms"] for i in items if i["unit"] == "docker"), 0),
        "swap": swap_wait(),
    }))


def root():
    if os.geteuid() != 0:
        sys.exit("root only")


def cmd_boot_timeout(n):
    root()
    n = max(1, min(30, int(n)))
    if limine_confs():
        for conf in limine_confs():
            text = open(conf).read()
            text = re.sub(r"^timeout:.*$", f"timeout: {n}", text, flags=re.M) if re.search(r"^timeout:", text, re.M) \
                else f"timeout: {n}\n" + text
            with open(conf, "w") as f:
                f.write(text)
        # Without this, Limine (with Secure Boot) rejects the changed config and doesn't boot
        subprocess.run([LIMINE_REFRESH], check=True)
        return
    text = open(GRUB).read()
    text = re.sub(r"^GRUB_TIMEOUT=.*$", f"GRUB_TIMEOUT={n}", text, flags=re.M) if re.search(r"^GRUB_TIMEOUT=", text, re.M) \
        else text + f"\nGRUB_TIMEOUT={n}\n"
    with open(GRUB, "w") as f:
        f.write(text)
    subprocess.run(["grub-mkconfig", "-o", "/boot/grub/grub.cfg"], check=True)


def cmd_docker(mode):
    root()
    if mode == "on-demand":
        subprocess.run(["systemctl", "disable", "docker.service"], check=True)
        subprocess.run(["systemctl", "enable", "docker.socket"], check=True)
    else:
        subprocess.run(["systemctl", "enable", "docker.service"], check=True)


def cmd_audio(state):
    root()
    for f in OLD_AUDIO_CONFS:
        if os.path.exists(f):
            os.unlink(f)
    if state == "on":
        with open(AUDIO_CONF, "w") as f:
            f.write(AUDIO_TEXT)
    elif os.path.exists(AUDIO_CONF):
        os.unlink(AUDIO_CONF)


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "info"
    if cmd == "info":
        cmd_info()
    elif cmd == "boot-timeout" and len(argv) > 2:
        cmd_boot_timeout(argv[2])
    elif cmd == "docker" and len(argv) > 2 and argv[2] in ("on-demand", "boot"):
        cmd_docker(argv[2])
    elif cmd == "audio-fix" and len(argv) > 2 and argv[2] in ("on", "off"):
        cmd_audio(argv[2])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
