#!/usr/bin/env python3
"""Disk health (SMART) for Settings → Disks.

  check       (root) reads SMART from each disk with smartctl and writes /var/lib/shell/disk-health.json (run by the timer)
  install     (root) copies this script to /usr/local/lib/shell, installs the service + timer (daily and at boot)
              and a polkit rule so "Check now" doesn't ask for a password; runs the first read
  uninstall   (root) removes it all (keeps the JSON)
  roles       (user) what's on each disk (system, Windows, swap…) according to lsblk, as JSON
"""
import argparse, glob, json, os, shutil, subprocess, sys, time

OUT = "/var/lib/shell/disk-health.json"
LIB = "/usr/local/lib/shell/disk_health.py"
UNIT = "shell-disk-health"
SERVICE = f"/etc/systemd/system/{UNIT}.service"
TIMER = f"/etc/systemd/system/{UNIT}.timer"
POLKIT = f"/etc/polkit-1/rules.d/50-{UNIT}.rules"

SERVICE_TEXT = f"""[Unit]
Description=Read disk health (SMART) for the shell

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 -B {LIB} check
Nice=10
IOSchedulingClass=idle
"""
TIMER_TEXT = """[Unit]
Description=Read disk health (SMART) daily and at boot

[Timer]
OnBootSec=2min
OnCalendar=daily
RandomizedDelaySec=10min
Persistent=true

[Install]
WantedBy=timers.target
"""
# Only starting this service, and only for admins (wheel)
POLKIT_TEXT = f"""polkit.addRule(function(action, subject) {{
    if (action.id == "org.freedesktop.systemd1.manage-units" && action.lookup("unit") == "{UNIT}.service"
        && action.lookup("verb") == "start" && subject.isInGroup("wheel") && subject.local && subject.active)
        return polkit.Result.YES;
}});
"""


def smart(dev):
    r = subprocess.run(["smartctl", "-j", "-a", dev], capture_output=True, text=True)
    try:
        return json.loads(r.stdout)
    except ValueError:
        return None


def read_drive(dev, prev):
    d = smart(dev)
    if not d or "model_name" not in d:
        return None
    serial = d.get("serial_number", dev)
    drive = {"device": dev, "model": d["model_name"].strip(), "serial": serial,
             "bytes": d.get("user_capacity", {}).get("bytes", 0) or d.get("nvme_total_capacity", 0)}
    nv = d.get("nvme_smart_health_information_log")
    if nv:
        cw = nv.get("critical_warning", 0)
        drive.update(used=nv.get("percentage_used", 0), written=nv.get("data_units_written", 0) * 512000,
                     hours=nv.get("power_on_hours", 0), errors=nv.get("media_errors", 0),
                     spare=nv.get("available_spare", 100), spareMin=nv.get("available_spare_threshold", 10),
                     # 0x04 degraded reliability, 0x08 read only, 0x10 volatile backup: the disk says it's failing.
                     # 0x01 (low spare) counts as "watch"; 0x02 (temperature) doesn't count: it's transient
                     failing=bool(cw & 0x1C), lowSpare=bool(cw & 0x01))
    else:  # SATA: the basics
        attrs = {a["name"]: a["raw"]["value"] for a in d.get("ata_smart_attributes", {}).get("table", [])}
        drive.update(used=100 - min(100, attrs.get("Wear_Leveling_Count", 100)) if "Wear_Leveling_Count" in attrs else None,
                     written=attrs.get("Total_LBAs_Written", 0) * 512, hours=d.get("power_on_time", {}).get("hours", 0),
                     errors=attrs.get("Reallocated_Sector_Ct", 0) + attrs.get("Current_Pending_Sector", 0),
                     spare=None, spareMin=None, failing=not d.get("smart_status", {}).get("passed", True), lowSpare=False)
    # "New" errors: the ones that appeared since this disk started being watched
    old = prev.get(serial, {})
    drive["baseline"] = old.get("baseline", drive["errors"])
    drive["newErrors"] = max(0, drive["errors"] - drive["baseline"])
    if drive["failing"]:
        drive["state"] = "failing"
    elif drive["newErrors"] > 0 or drive["lowSpare"] or (drive["used"] or 0) >= 80:
        drive["state"] = "watch"
    else:
        drive["state"] = "ok"
    return drive


def cmd_check(_):
    if os.geteuid() != 0:
        sys.exit("root only (the timer runs it)")
    prev = {}
    try:
        prev = {d["serial"]: d for d in json.load(open(OUT))["drives"]}
    except (OSError, ValueError, KeyError):
        pass
    devs = sorted(glob.glob("/dev/nvme[0-9]")) + sorted(glob.glob("/dev/sd[a-z]"))
    drives = [d for d in (read_drive(dev, prev) for dev in devs) if d]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    tmp = OUT + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"checked": int(time.time() * 1000), "drives": drives}, f, indent=1)
    os.chmod(tmp, 0o644)
    os.replace(tmp, OUT)


def cmd_install(_):
    if os.geteuid() != 0:
        sys.exit("root only: sudo disk_health.py install")
    if not shutil.which("smartctl"):
        subprocess.run(["pacman", "-S", "--needed", "--noconfirm", "smartmontools"], check=True)
    # The service runs as root: a root-owned copy, never the repo file (the user can edit it)
    os.makedirs(os.path.dirname(LIB), exist_ok=True)
    shutil.copyfile(os.path.abspath(__file__), LIB)
    os.chmod(LIB, 0o755)
    for path, text in ((SERVICE, SERVICE_TEXT), (TIMER, TIMER_TEXT), (POLKIT, POLKIT_TEXT)):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)
        os.chmod(path, 0o644)
    subprocess.run(["systemctl", "daemon-reload"], check=True)
    subprocess.run(["systemctl", "enable", "--now", f"{UNIT}.timer"], check=True)
    subprocess.run(["systemctl", "start", "--no-block", f"{UNIT}.service"], check=True)


def cmd_uninstall(_):
    if os.geteuid() != 0:
        sys.exit("root only: sudo disk_health.py uninstall")
    subprocess.run(["systemctl", "disable", "--now", f"{UNIT}.timer"], check=False)
    for path in (SERVICE, TIMER, POLKIT, LIB):
        if os.path.exists(path):
            os.unlink(path)
    subprocess.run(["systemctl", "daemon-reload"], check=False)


def short(model):
    first = model.replace("_", " ").split()[0]
    return {"WD": "WD", "WDC": "WD"}.get(first, first)


def cmd_roles(_):
    """{ serial: { name, model, role, link, read, write… } } with what's on each disk and its speed"""
    # Here and not above: the root copy in /usr/local/lib only runs `check` and has no drive_specs.py beside it
    from drive_specs import specs
    tree = json.loads(subprocess.run(["lsblk", "-J", "-b", "-o", "NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,UUID,MODEL,SERIAL"],
                                     capture_output=True, text=True, check=True).stdout)["blockdevices"]
    disks = [d for d in tree if d["type"] == "disk" and not d["name"].startswith(("zram", "loop"))]
    parts = {d["name"]: d.get("children", []) for d in disks}
    # A multi-disk btrfs shows as mounted on just one: recognized by UUID
    root_uuid = next((p["uuid"] for ps in parts.values() for p in ps if "/" in (p.get("mountpoints") or [])), None)
    root_disks = [d for d in disks if any(p.get("uuid") == root_uuid for p in parts[d["name"]])]
    out = {}
    for d in disks:
        roles = []
        for p in parts[d["name"]]:
            mounts = [m for m in (p.get("mountpoints") or []) if m]
            if root_uuid and p.get("uuid") == root_uuid:
                others = [short(o["model"] or o["name"]) for o in root_disks if o is not d]
                roles.append("Linux system" + (f" (together with the {' and '.join(others)})" if others else ""))
            elif p.get("fstype") == "ntfs":
                roles.append("Windows")
            elif p.get("fstype") == "swap" or "[SWAP]" in mounts:
                roles.append("swap")
            else:
                roles += [m for m in mounts if m != "/"]
        roles = sorted(dict.fromkeys(roles), key=lambda r: not r.startswith("Linux system"))
        role = ", ".join(roles[:-1]) + " and " + roles[-1] if len(roles) > 1 else (roles[0] if roles else "Not in use")
        out[(d.get("serial") or d["name"]).strip()] = {
            "name": d["name"], "model": (d.get("model") or "").strip(), "role": role,
            **specs(d["name"], d.get("model") or "", int(d.get("size") or 0))}
    print(json.dumps(out))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("check", "install", "uninstall", "roles"):
        sub.add_parser(name)
    args = ap.parse_args()
    {"check": cmd_check, "install": cmd_install, "uninstall": cmd_uninstall, "roles": cmd_roles}[args.cmd](args)


if __name__ == "__main__":
    main()
