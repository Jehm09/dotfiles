pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Commits de end-4 que todavía no están en tu clon (por si vale la pena copiar algo). Mira el clon que dejó el
// shell viejo; con el aviso activo revisa cada 6 h y notifica una sola vez por cada novedad.
Singleton {
    id: root

    readonly property string clone: (Quickshell.env("XDG_DATA_HOME") || Paths.home + "/.local/share") + "/dotfiles/upstream"
    readonly property string repoUrl: "https://github.com/end-4/dots-hyprland"
    readonly property bool notify: Config.options.updates.end4Notify

    property bool available: true
    property bool fetched: true
    property var commits: []          // [{ hash, time, subject }], el más nuevo primero
    property string base: ""
    property real checkedAt: 0
    readonly property int count: commits.length
    readonly property bool checking: proc.running
    readonly property string compareUrl: base ? `${repoUrl}/compare/${base}...main` : `${repoUrl}/commits/main`

    function check() { if (!proc.running) proc.running = true; }

    Process {
        id: proc
        // Base: tu rama del clon (mine); sin ella, HEAD. Exit 3 = no hay clon.
        command: ["bash", "-c", `
            [ -d "$1/.git" ] || exit 3
            timeout 30 git -C "$1" fetch -q origin 2>/dev/null || echo nofetch >&2
            base=$(git -C "$1" rev-parse -q --verify --short=7 mine || git -C "$1" rev-parse --short=7 HEAD)
            echo "$base"
            git -C "$1" log --format='%h%x09%ct%x09%s' "$base"..origin/main`, "_", root.clone]
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: code => {
            root.available = code !== 3;
            root.checkedAt = Date.now();
            if (code !== 0) { root.commits = []; return; }
            root.fetched = !err.text.includes("nofetch");
            const lines = out.text.split("\n").filter(l => l.length > 0);
            root.base = lines.shift() ?? "";
            root.commits = lines.map(l => {
                const [hash, time, ...rest] = l.split("\t");
                return { hash, time: Number(time) * 1000, subject: rest.join("\t") };
            });
            root.maybeNotify();
        }
    }

    // Se recuerda el último commit avisado para no repetir la notificación tras cada revisión
    FileView {
        id: seenFile
        path: Paths.shellState + "/end4.json"
        blockLoading: true
        atomicWrites: true
        JsonAdapter { id: seen; property string notifiedHead: "" }
    }
    function maybeNotify() {
        if (!notify || count === 0 || commits[0].hash === seen.notifiedHead) return;
        seen.notifiedHead = commits[0].hash;
        seenFile.writeAdapter();
        Quickshell.execDetached(["notify-send", "-a", "Shell", "-i", "system-software-update",
            count === 1 ? "1 new end-4 commit" : `${count} new end-4 commits`,
            commits.slice(0, 3).map(c => "• " + c.subject).join("\n")]);
    }

    Timer {
        running: root.notify
        interval: 6 * 3600 * 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.check()
    }
}
