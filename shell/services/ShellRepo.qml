pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// El repo dotfiles (donde vive el shell) frente a GitHub: commits nuevos que subiste desde otro equipo, cambios
// locales sin subir y `git pull`. Con el aviso activo revisa cada 6 h y notifica una sola vez por cada novedad.
Singleton {
    id: root

    function load() {}   // shell.qml lo toca para que el aviso funcione sin abrir Settings
    readonly property bool notify: Config.options.updates.repoNotify
    property bool tracked: true
    property bool fetched: true
    property int localChanges: 0
    property var commits: []          // [{ hash, time, subject }], el más nuevo primero
    property real checkedAt: 0
    readonly property int behind: commits.length
    readonly property bool checking: proc.running

    function check() { if (!proc.running && !pulling) proc.running = true; }
    // Con el botón: además deja de mostrar el resultado de la última actualización
    function checkAgain() { clearResult(); check(); }
    function clearResult() {
        if (!run || seen.clearedRun === run.started) return;
        seen.clearedRun = run.started;
        seenFile.writeAdapter();
    }

    // ---- actualizar: scripts/system/shell-update.sh corre aparte, porque los archivos nuevos recargan el shell y la
    // recarga mata a sus procesos. Su avance (pasos, última línea del log, resultado) llega por un JSON ----
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string runFile: runtimeDir + "/shell-update.json"
    property var run: null
    property bool starting: false
    property real launchedAt: 0
    property bool aliveKnown: false
    property bool runAlive: false
    readonly property bool pulling: starting || (run?.state === "running" && (runAlive || !aliveKnown))
    readonly property bool interrupted: run?.state === "running" && aliveKnown && !runAlive && !starting
    readonly property bool resultFailed: run?.state === "error" || interrupted
    // Resultado de la última, hasta revisar o actualizar a mano ("" = nada que mostrar)
    readonly property string result: !run || pulling || run.started <= seen.clearedRun ? ""
        : interrupted ? "Couldn't update: it stopped halfway (see the log)" : (run.message ?? "")

    function pull() {
        if (proc.running || pulling) return;
        clearResult();
        starting = true;
        launchedAt = Date.now();
        startTimeout.restart();
        Quickshell.execDetached(["setsid", "-f", Paths.scripts + "/system/shell-update.sh", Quickshell.shellPath(""), runFile,
            runtimeDir + "/shell-update.log", String(behind)]);
    }
    function openLog() {
        if (run?.log) Quickshell.execDetached([Config.options.launcher.terminal, "--title", "Shell update log", "less", "-R", "+G", run.log]);
    }
    // Al terminar: revisar de nuevo (commits pendientes, cambios locales)
    onPullingChanged: if (!pulling) check()
    Timer { id: startTimeout; interval: 10000; onTriggered: root.starting = false }

    FileView {
        id: runView
        path: root.runFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let r = null;
            try { r = JSON.parse(text()); } catch (e) { return; }
            if (r.pid !== root.run?.pid) { root.aliveKnown = false; alive.running = true; }
            root.run = r;
            if (root.starting && r.started >= root.launchedAt - 2000) root.starting = false;
        }
    }
    // Mientras corre: relee el estado (por si se pierde el aviso de cambios) y confirma que el proceso sigue vivo
    Timer {
        running: root.pulling
        interval: 1000; repeat: true
        onTriggered: { runView.reload(); if (root.run?.state === "running" && !alive.running) alive.running = true; }
    }
    Process {
        id: alive
        command: ["kill", "-0", String(root.run?.pid ?? 0)]
        onExited: code => { root.runAlive = code === 0; root.aliveKnown = true; }
    }

    Process {
        id: proc
        workingDirectory: Quickshell.shellPath("")
        // 1.ª línea: archivos del shell en git, cambios locales; después los commits que faltan traer
        command: ["bash", "-c", `
            timeout 30 git fetch -q 2>/dev/null || echo nofetch >&2
            echo "$(git ls-files -- . | head -1 | wc -l) $(git status --porcelain -- .. | wc -l)"
            git log --format='%h%x09%ct%x09%s' HEAD..@{u} 2>/dev/null`]
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: {
            const lines = out.text.split("\n").filter(l => l.length > 0);
            const [t, l] = (lines.shift() ?? "0 0").split(" ").map(Number);
            root.tracked = t > 0;
            root.localChanges = l || 0;
            root.fetched = !err.text.includes("nofetch");
            root.commits = lines.map(line => {
                const [hash, time, ...rest] = line.split("\t");
                return { hash, time: Number(time) * 1000, subject: rest.join("\t") };
            });
            root.checkedAt = Date.now();
            root.maybeNotify();
        }
    }

    // Se recuerda el último commit avisado para no repetir la notificación tras cada revisión
    FileView {
        id: seenFile
        path: Paths.shellState + "/repo-updates.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        JsonAdapter { id: seen; property string notifiedHead: ""; property real clearedRun: 0 }
    }
    function maybeNotify() {
        if (!notify || behind === 0 || commits[0].hash === seen.notifiedHead) return;
        seen.notifiedHead = commits[0].hash;
        seenFile.writeAdapter();
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-i", "system-software-update",
            behind === 1 ? "1 new commit in your dotfiles" : `${behind} new commits in your dotfiles`,
            commits.slice(0, 3).map(c => "• " + c.subject).join("\n") + "\nSettings → Update to pull them"]);
    }

    Timer {
        running: root.notify
        interval: 6 * 3600 * 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }
}
