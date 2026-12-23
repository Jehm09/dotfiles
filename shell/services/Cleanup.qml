pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Settings → Cleanup: lo que mide y borra scripts/system/cleanup.py (tamaños, última limpieza y avance en
// cleanup.json), el aviso cuando hay mucho para borrar y la limpieza automática de lo seguro que no pide
// contraseña. La limpieza corre aparte del shell (setsid): sigue aunque se cierre Settings o se recargue.
// Lo del sistema usa sudo con la contraseña escrita en la página (igual que Update), validada antes de lanzar.
Singleton {
    id: root

    readonly property string script: Paths.scripts + "/system/cleanup.py"
    readonly property string stateFile: Paths.shellState + "/cleanup.json"
    readonly property string lockFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-cleanup.lock"
    readonly property string hookFile: "/etc/pacman.d/hooks/shell-paccache.hook"
    readonly property var cfg: Config.options.cleanup

    property var data: null
    readonly property var items: data?.items ?? ({})
    readonly property var disk: data?.disk ?? null
    readonly property var run: data?.run ?? null
    readonly property bool measuring: measureProc.running
    property bool lockAlive: false
    property bool starting: false
    property real launchedAt: 0
    // El JSON dice "running" para siempre si el proceso murió a mitad: manda el lock
    readonly property bool running: starting || (run?.state === "running" && lockAlive)
    property bool hookInstalled: false
    readonly property bool hookBusy: hookProc.running
    property string hookError: ""
    // Contraseña de sudo: idle | checking | wrong | failed (como Updates)
    property string authState: "idle"
    signal launched()

    // Grupos: safe (marcado por defecto), review (tú decides), no (no recomendado). Lo del sistema pide contraseña
    readonly property var rootIds: ["pkgcache", "coredumps", "journal", "orphans"]
    function group(id) {
        if (id === "mise" && items.mise?.active) return "review";
        return ({ docker: "review", dev: "review", orphans: "review", steam: "no", browsers: "no" })[id] ?? "safe";
    }
    readonly property var order: ["pkgcache", "paru", "yay", "mise", "coredumps", "journal", "trash", "docker", "dev", "orphans", "steam", "browsers"]
    readonly property var present: order.filter(id => items[id] !== undefined)
    readonly property var safeIds: present.filter(id => group(id) === "safe" && (items[id]?.size ?? 0) > 0)
    readonly property real safeTotal: safeIds.reduce((a, id) => a + items[id].size, 0)
    // Lo automático: lo seguro que no necesita contraseña (paquetes y logs los cubren el hook y systemd)
    readonly property var autoIds: safeIds.filter(id => !rootIds.includes(id))

    function size(n) {
        if (!(n > 0)) return "0 B";
        const units = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        // En base 1024 como df -h, du -h y paccache (lo que se ve en la terminal)
        while (n >= 1000 && i < units.length - 1) { n /= 1024; i++; }
        return (i < 2 || n >= 10 ? Math.round(n) : n.toFixed(1)) + " " + units[i];
    }

    function measure(ids) {
        if (measureProc.running || running) return;
        measureProc.command = ["nice", "-n", "10", "ionice", "-c3", "python3", "-B", script, "measure", ...(ids ?? [])];
        measureProc.running = true;
    }
    // Al abrir la página: se mide si no hay datos o tienen más de una hora
    function measureIfStale() {
        if (!data?.measuredAt || Date.now() - data.measuredAt > 3600000) measure();
    }
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    property var pending: null   // { ids, orphans, passFile } mientras se valida la contraseña
    function resetAuth() { if (!authProc.running) authState = "idle"; }
    // Con algo del sistema: sudo -k valida la contraseña y la deja en un archivo 0600 que el script lee y borra
    function startClean(ids, orphans, pass) {
        if (running || authProc.running || ids.length === 0) return;
        if (!ids.some(id => rootIds.includes(id))) { clean(ids, orphans, "", ""); launched(); return; }
        pending = { ids: ids, orphans: orphans, passFile: `${runtimeDir}/shell-cleanup-sudo-${Date.now()}`, pass: pass };
        authState = "checking";
        authProc.command = ["bash", "-c",
            'IFS= read -r pw; printf "%s\\n" "$pw" | sudo -k -S -p "" -v 2>/dev/null || exit 3; umask 077; printf "%s" "$pw" > "$1"',
            "bash", pending.passFile];
        authProc.stdinEnabled = true;
        authProc.running = true;
    }
    function clean(ids, orphans, notify, passFile) {
        if (running || ids.length === 0) return;
        const args = ["python3", "-B", script, "clean", ...ids, "--yes"];
        if (ids.includes("orphans")) args.push("--orphans", orphans.join(","));
        if (notify) args.push("--notify", notify);
        if (passFile) args.push("--sudo-pass-file", passFile);
        Quickshell.execDetached(["setsid", "-f", "bash", "-c", 'exec "$@" >/dev/null 2>&1 </dev/null', "bash", ...args]);
        launchedAt = Date.now();
        starting = true;
        startingTimeout.restart();
    }
    function openLog() {
        if (run?.log) Quickshell.execDetached([Config.options.launcher.terminal, "--title", "Cleanup log", "less", "+G", run.log]);
    }
    function load() {}   // shell.qml lo nombra al iniciar para que corran el aviso y la limpieza automática
    function setHook(on, pass) {
        if (hookProc.running) return;
        hookError = "";
        hookPass = pass;
        hookProc.command = ["bash", "-c",
            'IFS= read -r pw; printf "%s\\n" "$pw" | sudo -k -S -p "" -v 2>/dev/null || exit 3; printf "%s\\n" "$pw" | sudo -S -p "" -- python3 -B "$1" hook "$2"',
            "bash", script, on ? "on" : "off"];
        hookProc.stdinEnabled = true;
        hookProc.running = true;
    }
    property string hookPass: ""

    FileView {
        path: root.stateFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.data = JSON.parse(text());
                if (root.starting && root.run?.started >= root.launchedAt - 5000) root.starting = false;
                if (root.run?.state === "running") lockProc.running = true;
            } catch (e) { root.data = null; }
        }
    }

    Process {
        id: measureProc
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.data = JSON.parse(text); } catch (e) {}
                if (root.pendingReminder) root.remindIfNeeded();
            }
        }
    }
    // flock -n falla mientras una limpieza tiene el lock
    Process {
        id: lockProc
        command: ["flock", "-n", root.lockFile, "true"]
        onExited: code => { root.lockAlive = code !== 0; if (root.lockAlive) root.starting = false; }
    }
    Timer { interval: 2000; repeat: true; running: root.run?.state === "running"; onTriggered: lockProc.running = true }
    Timer { id: startingTimeout; interval: 20000; onTriggered: root.starting = false }

    Process {
        id: hookCheck
        command: ["test", "-f", root.hookFile]
        running: true
        onExited: code => root.hookInstalled = code === 0
    }
    // La contraseña entra solo por stdin; exit 3 = incorrecta
    Process {
        id: hookProc
        onRunningChanged: {
            if (!running) return;
            write(root.hookPass + "\n");
            root.hookPass = "";
            stdinEnabled = false;
        }
        onExited: code => {
            root.hookError = code === 0 ? "" : code === 3 ? "Wrong password" : `Couldn't change the hook (exit code ${code})`;
            hookCheck.running = true;
        }
    }
    Process {
        id: authProc
        onRunningChanged: {
            if (!running) return;
            write(root.pending.pass + "\n");
            root.pending.pass = "";
            stdinEnabled = false;
        }
        onExited: code => {
            const p = root.pending;
            root.pending = null;
            if (code === 0) { root.authState = "idle"; root.clean(p.ids, p.orphans, "", p.passFile); root.launched(); passFileCleanup.file = p.passFile; passFileCleanup.restart(); }
            else root.authState = code === 3 ? "wrong" : "failed";
        }
    }
    // Si el script no llegó a arrancar, el archivo con la contraseña no queda dando vueltas
    Timer { id: passFileCleanup; property string file; interval: 60000; onTriggered: Quickshell.execDetached(["rm", "-f", "--", file]) }

    // ---- aviso y limpieza automática (al iniciar sesión y cada 6 h) ----
    FileView {
        id: scheduleFile
        path: Paths.shellState + "/cleanup-schedule.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoadFailed: writeAdapter()
        // autoSince: la limpieza automática cuenta desde que se activó, no borra nada la primera vez
        JsonAdapter { id: schedule; property real autoSince: 0; property real lastChecked: 0; property real lastReminded: 0 }
    }
    readonly property int autoDays: cfg.auto === "weekly" ? 7 : cfg.auto === "monthly" ? 30 : 0
    property bool pendingReminder: false

    function tick() {
        const now = Date.now(), day = 86400000;
        if (running) return;
        if (autoDays > 0) {
            if (!schedule.autoSince) { schedule.autoSince = now; scheduleFile.writeAdapter(); }
            const last = Math.max(data?.lastCleaned ?? 0, schedule.autoSince);
            if (now - last >= autoDays * day && autoIds.length > 0) {
                clean(autoIds, [], cfg.auto, "");
                return;
            }
        } else if (schedule.autoSince) { schedule.autoSince = 0; scheduleFile.writeAdapter(); }
        if (cfg.remind && now - schedule.lastChecked >= day && now - schedule.lastReminded >= 7 * day) {
            schedule.lastChecked = now;
            scheduleFile.writeAdapter();
            pendingReminder = true;
            measure();
        }
    }
    function remindIfNeeded() {
        pendingReminder = false;
        const lowDisk = disk && disk.free / disk.size < 0.15;
        if (safeTotal < 20e9 && !lowDisk) return;
        schedule.lastReminded = Date.now();
        scheduleFile.writeAdapter();
        reminder.command = ["notify-send", "-a", "Cleanup", "-i", "edit-clear-all", "-A", "open=Open Cleanup",
            `You can free ${size(safeTotal)}`,
            lowDisk ? `The disk is ${Math.round(100 * disk.free / disk.size)}% free. Open Cleanup to see what can go.`
                    : "Package and build caches have grown. Open Cleanup to see what."];
        reminder.running = true;
    }
    Process {
        id: reminder
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "open") GlobalState.openSettings("cleanup") }
    }
    Timer { interval: 3 * 60000; running: true; onTriggered: { root.tick(); periodic.start(); } }
    Timer { id: periodic; interval: 6 * 3600000; repeat: true; onTriggered: root.tick() }
}
