#!/usr/bin/env python3
"""Settings → Cleanup: mide y limpia cachés y restos que llenan el disco.

  cleanup.py measure [ids…]                 mide (todo o esos ids) y lo guarda en el archivo de estado
  cleanup.py clean ids… [--orphans a,b]     muestra exactamente qué borraría (dry-run, por defecto)
  cleanup.py clean ids… --yes [--notify] [--sudo-pass-file F]
                                            lo borra; lo del sistema pasa por un solo sudo con la contraseña de F
  cleanup.py root ids… --yes                (lo llama clean vía sudo) la parte que necesita root
  sudo cleanup.py hook on|off               hook de pacman que recorta la caché de paquetes tras cada update

El estado (tamaños, última limpieza y avance de la corrida) va a $XDG_STATE_HOME/shell/cleanup.json, que el
shell lee (services/Cleanup.qml). Solo borra rutas fijas de este archivo: nada que venga de argumentos.
"""
import argparse
import concurrent.futures as cf
import fcntl
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
CACHE = os.environ.get("XDG_CACHE_HOME") or f"{HOME}/.cache"
STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or f"{HOME}/.local/state", "shell")
STATE = f"{STATE_DIR}/cleanup.json"
LOG = f"{STATE_DIR}/cleanup.log"
LOCK = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "shell-cleanup.lock")
COREDUMPS = "/var/lib/systemd/coredump"
JOURNAL = "/var/log/journal"
KEEP_VERSIONS = 2
JOURNAL_KEEP_DAYS = 14

ROOT_IDS = ["pkgcache", "coredumps", "journal", "orphans"]
USER_IDS = ["paru", "yay", "mise", "trash", "docker", "dev", "steam", "browsers"]
LABELS = {"pkgcache": "Package cache", "paru": "AUR builds (paru)", "yay": "AUR builds (yay)",
          "mise": "Old tool versions (mise)", "coredumps": "Crash dumps", "journal": "System logs",
          "trash": "Trash and thumbnails", "docker": "Docker", "dev": "Developer caches",
          "orphans": "Packages nothing needs", "steam": "Steam shader cache", "browsers": "Browser caches"}


def user_paths(item):
    """Carpetas cuyo contenido se vacía (la carpeta en sí queda)."""
    if item == "paru":
        return [f"{CACHE}/paru/clone"]
    if item == "yay":
        return [f"{CACHE}/yay"]
    if item == "mise":
        return [f"{HOME}/.local/share/mise", f"{CACHE}/mise"]
    if item == "trash":
        return [f"{HOME}/.local/share/Trash/files", f"{HOME}/.local/share/Trash/info",
                f"{HOME}/.local/share/Trash/expunged", f"{CACHE}/thumbnails"]
    if item == "steam":
        return [f"{HOME}/.local/share/Steam/steamapps/shadercache"]
    if item == "browsers":
        return [f"{CACHE}/BraveSoftware", f"{CACHE}/google-chrome", f"{CACHE}/chromium", f"{CACHE}/mozilla"]
    if item == "dev":
        return [p for _, p in dev_parts()]
    return []


# Lo que se conserva dentro de una carpeta que se vacía: yay guarda ahí el registro de sus paquetes -git
KEEP = {"vcs.json"}


def contents(path):
    """Lo que se borraría de path: todo menos lo de KEEP."""
    try:
        return [e.path for e in os.scandir(path) if e.name not in KEEP]
    except OSError:
        return []


def dev_parts():
    gomod, gocache = f"{HOME}/go/pkg/mod", f"{CACHE}/go-build"
    try:
        out = subprocess.run(["go", "env", "GOMODCACHE", "GOCACHE"], capture_output=True, text=True, timeout=10)
        lines = out.stdout.split()
        if out.returncode == 0 and len(lines) == 2:
            gomod, gocache = lines
    except (OSError, subprocess.TimeoutExpired):
        pass
    return [("Gradle", f"{HOME}/.gradle/caches"), ("Go", gomod), ("Go", gocache), ("pip", f"{CACHE}/pip"),
            ("Hugging Face", f"{CACHE}/huggingface"), ("Playwright", f"{CACHE}/ms-playwright"),
            ("npm", f"{HOME}/.npm/_cacache")]


# ---------- medir ----------

def du(paths):
    paths = [p for p in paths if os.path.lexists(p)]
    if not paths:
        return 0
    out = subprocess.run(["du", "-sxcB1", *paths], capture_output=True, text=True)
    last = out.stdout.strip().splitlines()[-1:] or ["0"]
    return int(last[0].split()[0])


def file_sizes(folder, older_than=None):
    total = count = 0
    try:
        for e in os.scandir(folder):
            st = e.stat(follow_symlinks=False)
            if not stat.S_ISREG(st.st_mode) or (older_than and st.st_mtime > older_than):
                continue
            total += st.st_blocks * 512
            count += 1
    except OSError:
        pass
    return total, count


def human_to_bytes(text):
    m = re.match(r"([\d.]+)\s*([KMGTP]?i?B)", text.strip())
    if not m:
        return 0
    unit = m.group(2)
    base = 1024 if "i" in unit else 1000
    return int(float(m.group(1)) * base ** " KMGTP".index(unit[0] if unit[0] in "KMGTP" else " "))


def measure_pkgcache():
    if not shutil.which("paccache"):
        return {"size": 0, "count": 0, "error": "paccache isn't installed (pacman-contrib)"}
    out = subprocess.run(["paccache", "-dk", str(KEEP_VERSIONS)], capture_output=True, text=True).stdout
    m = re.search(r"(\d+) candidates \(disk space saved: ([^)]+)\)", out)
    total = sum(1 for f in os.listdir("/var/cache/pacman/pkg") if ".pkg.tar" in f and not f.endswith(".sig"))
    return {"size": human_to_bytes(m.group(2)) if m else 0, "count": int(m.group(1)) if m else 0, "total": total}


def measure_journal():
    # --vacuum-time borra los archivos ya cerrados cuyas entradas son todas más viejas que el límite
    limit = time.time() - JOURNAL_KEEP_DAYS * 86400
    size = count = 0
    try:
        for machine in os.scandir(JOURNAL):
            if machine.is_dir():
                s, c = file_sizes(machine.path, older_than=limit)
                size, count = size + s, count + c
    except OSError:
        pass
    return {"size": size, "count": count}


def measure_docker():
    if not shutil.which("docker"):
        return None
    try:
        out = subprocess.run(["docker", "system", "df", "--format", "{{json .}}"], capture_output=True, text=True, timeout=20)
    except subprocess.TimeoutExpired:
        return {"size": 0, "error": "Docker didn't answer"}
    if out.returncode != 0:
        return {"size": 0, "error": "Docker isn't running"}
    parts = {}
    for line in out.stdout.splitlines():
        row = json.loads(line)
        if row["Type"] in ("Images", "Build Cache"):
            parts[row["Type"]] = human_to_bytes(row["Reclaimable"].split("(")[0])
    return {"size": sum(parts.values()), "parts": [{"name": k, "size": v} for k, v in parts.items()]}


def measure_dev():
    parts = {}
    for name, path in dev_parts():
        parts[name] = parts.get(name, 0) + du([path])
    return {"size": sum(parts.values()), "parts": [{"name": k, "size": v} for k, v in parts.items() if v > 0]}


def measure_orphans():
    names = subprocess.run(["pacman", "-Qdtq"], capture_output=True, text=True).stdout.split()
    if not names:
        return {"size": 0, "count": 0, "packages": []}
    info = subprocess.run(["pacman", "-Qi", *names], capture_output=True, text=True, env={**os.environ, "LC_ALL": "C"}).stdout
    packages = []
    for block in info.split("\n\n"):
        name = re.search(r"^Name\s*:\s*(\S+)", block, re.M)
        size = re.search(r"^Installed Size\s*:\s*(.+)$", block, re.M)
        if name:
            packages.append({"name": name.group(1), "size": human_to_bytes(size.group(1).replace(" ", "")) if size else 0})
    return {"size": sum(p["size"] for p in packages), "count": len(packages), "packages": packages}


def mise_active():
    # Si fish (o un config.toml de mise) todavía lo usa, sus instalaciones no son restos
    if os.path.exists(f"{HOME}/.config/mise/config.toml"):
        return True
    fish = f"{HOME}/.config/fish"
    for root, _, files in os.walk(fish):
        for f in files:
            try:
                with open(os.path.join(root, f), errors="ignore") as fh:
                    if "mise activate" in fh.read():
                        return True
            except OSError:
                pass
    return False


def measure_item(item):
    if item == "pkgcache":
        return measure_pkgcache()
    if item == "coredumps":
        size, count = file_sizes(COREDUMPS)
        return {"size": size, "count": count}
    if item == "journal":
        return measure_journal()
    if item == "docker":
        return measure_docker()
    if item == "dev":
        return measure_dev()
    if item == "orphans":
        return measure_orphans()
    paths = [p for p in user_paths(item) if os.path.isdir(p)]
    if not paths:
        return None  # no aplica en este equipo (sin yay, sin Steam…)
    found = [c for p in paths for c in contents(p)]
    result = {"size": du(found), "count": len(found)}
    if item == "mise":
        result["active"] = mise_active()
    if item == "browsers":
        result["running"] = browsers_running()
    return result


def browsers_running():
    return [b for b in ("brave", "chrome", "chromium", "firefox") if subprocess.run(["pgrep", "-x", b], capture_output=True).returncode == 0]


def disk():
    st = os.statvfs("/")
    size, free = st.f_blocks * st.f_frsize, st.f_bavail * st.f_frsize
    devices = 1
    try:
        uuid = subprocess.run(["findmnt", "-no", "UUID", "/"], capture_output=True, text=True).stdout.strip()
        if uuid and os.path.isdir(f"/sys/fs/btrfs/{uuid}/devices"):
            devices = len(os.listdir(f"/sys/fs/btrfs/{uuid}/devices"))
    except OSError:
        pass
    return {"size": size, "free": free, "used": size - free, "devices": devices}


def measure(ids):
    with cf.ThreadPoolExecutor(max_workers=6) as pool:
        results = dict(zip(ids, pool.map(measure_item, ids)))
    return {k: v for k, v in results.items() if v is not None}, [k for k, v in results.items() if v is None]


# ---------- estado ----------

def load_state():
    try:
        with open(STATE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_state(state):
    os.makedirs(STATE_DIR, exist_ok=True)
    tmp = f"{STATE}.tmp"
    with open(tmp, "w") as f:
        json.dump(state, f)
    os.replace(tmp, STATE)


def lock_or_exit():
    fd = os.open(LOCK, os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        print("Another cleanup is running", file=sys.stderr)
        sys.exit(75)
    return fd


def now_ms():
    return int(time.time() * 1000)


def store_measure(state, items, gone):
    state.setdefault("items", {}).update(items)
    for k in gone:
        state["items"].pop(k, None)
    state["disk"] = disk()
    state["measuredAt"] = now_ms()


def cmd_measure(args):
    lock_or_exit()
    ids = [i for i in ROOT_IDS + USER_IDS if i in args.ids] or ROOT_IDS + USER_IDS
    items, gone = measure(ids)
    state = load_state()
    if not args.ids:
        state["items"] = {}
    store_measure(state, items, gone)
    save_state(state)
    print(json.dumps(state))


# ---------- limpiar ----------

def empty_dir(path, log):
    """Borra el contenido de path (no la carpeta). Los archivos de solo lectura (caché de módulos de Go) también."""
    def force(func, p, _exc):
        os.chmod(os.path.dirname(p), 0o700)
        if os.path.isdir(p) and not os.path.islink(p):
            os.chmod(p, 0o700)
        func(p)
    if not os.path.isdir(path) or os.path.islink(path):
        return
    for e in os.scandir(path):
        if e.name in KEEP:
            continue
        if e.is_dir(follow_symlinks=False):
            shutil.rmtree(e.path, onexc=force) if sys.version_info >= (3, 12) else shutil.rmtree(e.path, onerror=force)
        else:
            os.unlink(e.path)
    print(f"emptied {path}", file=log, flush=True)


def plan(ids, orphans):
    """Lo que se borraría, para el dry-run."""
    lines = []
    for item in ids:
        if item == "pkgcache":
            lines.append(f"Package cache: paccache -rk{KEEP_VERSIONS} (keeps {KEEP_VERSIONS} versions of each package)")
        elif item == "coredumps":
            lines.append(f"Crash dumps: every file in {COREDUMPS}")
        elif item == "journal":
            lines.append(f"System logs: journalctl --vacuum-time={JOURNAL_KEEP_DAYS}d")
        elif item == "orphans":
            lines.append(f"Packages nothing needs: pacman -Rns {' '.join(orphans) or '(none chosen)'}")
        elif item == "docker":
            lines.append("Docker: docker builder prune -af; docker image prune -af (no containers or volumes)")
        else:
            for p in user_paths(item):
                if os.path.isdir(p):
                    lines.append(f"{LABELS[item]}: contents of {p}")
    return lines


def run_logged(cmd, log):
    print(f"$ {' '.join(cmd)}", file=log, flush=True)
    return subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT).returncode


def clean_user(item, log):
    if item == "docker":
        a = run_logged(["docker", "builder", "prune", "-af"], log)
        b = run_logged(["docker", "image", "prune", "-af"], log)
        if a or b:
            raise RuntimeError("docker prune failed")
        return
    if item == "browsers" and browsers_running():
        raise RuntimeError("Close the browser first")
    for p in user_paths(item):
        empty_dir(p, log)


def write_run(st, **run):
    st["run"] = {**st.get("run", {}), **run}
    save_state(st)


def cmd_clean(args):
    ids = [i for i in ROOT_IDS + USER_IDS if i in args.ids]
    orphans = [o for o in (args.orphans or "").split(",") if o]
    if not args.yes:
        print("Dry run (add --yes to delete):")
        for line in plan(ids, orphans):
            print("  " + line)
        return
    password = ""
    if args.sudo_pass_file:
        # La deja el shell (0600 en $XDG_RUNTIME_DIR) y se borra apenas se lee
        try:
            with open(args.sudo_pass_file) as f:
                password = f.read()
            os.unlink(args.sudo_pass_file)
        except OSError:
            pass
    lock_or_exit()
    # Tamaños de recién, no los de la última medición: "Freed" sale de la diferencia
    items, gone = measure(ids)
    state = load_state()
    store_measure(state, items, gone)
    ids = [i for i in ids if i not in gone]
    before = {k: state["items"].get(k, {}).get("size", 0) for k in ids}
    os.makedirs(STATE_DIR, exist_ok=True)
    log = open(LOG, "w")
    print(f"Cleanup {time.strftime('%F %T')}: {', '.join(ids)}", file=log, flush=True)
    failed, skipped = {}, []
    write_run(state, state="running", steps=ids, step=0, started=now_ms(), finished=0, message="", log=LOG,
              failed={}, auto=args.notify)

    root_ids = [i for i in ids if i in ROOT_IDS]
    if root_ids and not password:
        skipped = root_ids
    elif root_ids:
        # Una sola contraseña para todo lo del sistema (la validó el shell); el helper avisa cada paso por stdout
        cmd = ["sudo", "-k", "-S", "-p", "", "--", sys.executable, "-B", os.path.abspath(__file__), "root", *root_ids, "--yes"]
        if "orphans" in root_ids:
            cmd += ["--orphans", ",".join(orphans)]
        print(f"$ {' '.join(cmd)}", file=log, flush=True)
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=log, text=True)
        proc.stdin.write(password + "\n")
        proc.stdin.close()
        for line in proc.stdout:
            kind, _, rest = line.strip().partition(" ")
            item, _, msg = rest.partition(" ")
            if kind == "step" and item in ids:
                write_run(state, step=ids.index(item))
            elif kind == "fail":
                failed[item] = msg
        code = proc.wait()
        if code != 0 and not failed:
            failed.update({i: f"exit code {code}" for i in root_ids})

    for item in [i for i in ids if i not in ROOT_IDS]:
        write_run(state, step=ids.index(item))
        try:
            clean_user(item, log)
        except Exception as e:  # sigue con lo demás
            failed[item] = str(e)
            print(f"failed {item}: {e}", file=log, flush=True)

    done = [i for i in ids if i not in skipped]
    items, gone = measure(done)
    state = load_state()
    store_measure(state, items, gone)
    freed = sum(max(0, before[k] - state["items"].get(k, {}).get("size", 0)) for k in done)
    if skipped and len(skipped) == len(ids):
        result, message = "error", "Cancelled: nothing was deleted"
    elif failed or skipped:
        result = "warning"
        message = f"Freed {fmt(freed)}" + (f" · couldn't clean {', '.join(LABELS[k] for k in failed)}" if failed else "") \
            + (" · system items skipped (no password)" if skipped else "")
    else:
        result, message = "ok", f"Freed {fmt(freed)}"
    if result != "error":
        state["lastCleaned"], state["lastFreed"] = now_ms(), freed
    write_run(state, state=result, step=len(ids), finished=now_ms(), message=message, failed=failed, freed=freed)
    print(message, file=log, flush=True)
    if args.notify and freed > 0:
        subprocess.run(["notify-send", "-a", "Cleanup", "-i", "edit-clear-all", f"{args.notify.capitalize()} cleanup: {fmt(freed)} freed",
                        ", ".join(LABELS[k] for k in done if k not in failed)])


def cmd_root(args):
    if os.geteuid() != 0:
        sys.exit("root only (it runs through sudo)")
    if not args.yes:
        sys.exit("needs --yes")
    for item in [i for i in ROOT_IDS if i in args.ids]:
        print(f"step {item}", flush=True)
        try:
            if item == "pkgcache":
                code = subprocess.run(["paccache", "-rk", str(KEEP_VERSIONS)], stdout=sys.stderr).returncode
            elif item == "journal":
                code = subprocess.run(["journalctl", f"--vacuum-time={JOURNAL_KEEP_DAYS}d"], stdout=sys.stderr).returncode
            elif item == "coredumps":
                for e in os.scandir(COREDUMPS):
                    if e.is_file(follow_symlinks=False):
                        os.unlink(e.path)
                code = 0
            elif item == "orphans":
                # Solo los que siguen siendo huérfanos ahora (la lista pudo cambiar desde que se midió)
                now = set(subprocess.run(["pacman", "-Qdtq"], capture_output=True, text=True).stdout.split())
                chosen = [o for o in (args.orphans or "").split(",") if o in now]
                code = subprocess.run(["pacman", "-Rns", "--noconfirm", *chosen], stdout=sys.stderr).returncode if chosen else 0
            if code:
                print(f"fail {item} exit code {code}", flush=True)
        except OSError as e:
            print(f"fail {item} {e}", flush=True)


HOOK = "/etc/pacman.d/hooks/shell-paccache.hook"
HOOK_TEXT = f"""# Instalado desde Settings → Cleanup ("Trim the package cache after every update")
[Trigger]
Operation = Upgrade
Operation = Install
Operation = Remove
Type = Package
Target = *

[Action]
Description = Trimming the package cache (keeps {KEEP_VERSIONS} versions of each package)...
When = PostTransaction
Exec = /usr/bin/paccache -rk{KEEP_VERSIONS}
Depends = pacman-contrib
"""


def cmd_hook(args):
    if os.geteuid() != 0:
        sys.exit("root only: sudo cleanup.py hook on|off")
    if args.state == "on":
        os.makedirs(os.path.dirname(HOOK), exist_ok=True)
        with open(HOOK, "w") as f:
            f.write(HOOK_TEXT)
    elif os.path.exists(HOOK):
        os.unlink(HOOK)


def fmt(n):
    # Igual que el shell: base 1024 (como df -h y paccache) con nombres cortos
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1000 or unit == "TB":
            return f"{n:.0f} {unit}" if unit in ("B", "KB") or n >= 10 else f"{n:.1f} {unit}"
        n /= 1024


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    m = sub.add_parser("measure")
    m.add_argument("ids", nargs="*", default=[])
    for name in ("clean", "root"):
        c = sub.add_parser(name)
        c.add_argument("ids", nargs="+", choices=ROOT_IDS + USER_IDS)
        c.add_argument("--orphans", default="")
        c.add_argument("--yes", action="store_true", help="delete for real (without it, only shows what it would delete)")
        if name == "clean":
            c.add_argument("--notify", default="", help="notification title prefix after an automatic run (e.g. monthly)")
            c.add_argument("--sudo-pass-file", default="", help="file with the sudo password (deleted once read)")
    h = sub.add_parser("hook")
    h.add_argument("state", choices=["on", "off"])
    args = ap.parse_args()
    {"measure": cmd_measure, "clean": cmd_clean, "root": cmd_root, "hook": cmd_hook}[args.cmd](args)


if __name__ == "__main__":
    main()
