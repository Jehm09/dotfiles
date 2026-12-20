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
    property string result: ""
    property real checkedAt: 0
    readonly property int behind: commits.length
    readonly property bool checking: proc.running
    readonly property bool pulling: pullProc.running

    function check() { if (!proc.running && !pullProc.running) proc.running = true; }
    function pull() { if (!proc.running && !pullProc.running) { result = ""; pullProc.running = true; } }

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

    // Al guardar los archivos nuevos el shell se recarga solo; si cambió shellctl (Rust) se recompila
    Process {
        id: pullProc
        workingDirectory: Quickshell.shellPath("")
        command: ["bash", "-c", "old=$(git rev-parse HEAD); out=$(git pull --ff-only --quiet 2>&1) || { echo \"$out\" | tail -1; exit 1; }; "
            + "git diff --quiet \"$old\" HEAD -- tools/shellctl || (cd tools/shellctl && cargo build --release --quiet 2>&1 | tail -1); "
            + "echo \"OK $(git rev-list --count \"$old\"..HEAD)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const ok = text.match(/OK (\d+)/);
                root.result = ok ? `Updated: ${ok[1]} commit${ok[1] === "1" ? "" : "s"} pulled` : "Couldn't update: " + (text.trim().split("\n")[0] || "git pull failed");
                if (ok) root.commits = [];
            }
        }
    }

    // Se recuerda el último commit avisado para no repetir la notificación tras cada revisión
    FileView {
        id: seenFile
        path: Paths.shellState + "/repo-updates.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        JsonAdapter { id: seen; property string notifiedHead: "" }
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
