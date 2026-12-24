pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The dotfiles repo (where the shell lives) vs GitHub: new commits pushed from another machine, unpushed
// local changes and `git pull`. With the notice on it checks every 6 h and notifies once per novelty.
Singleton {
    id: root

    function load() {}   // shell.qml touches it so the notice works without opening Settings
    readonly property bool notify: Config.options.updates.repoNotify
    property bool tracked: true
    property bool fetched: true
    property int localChanges: 0
    property var commits: []          // [{ hash, time, subject }], newest first
    property real checkedAt: 0
    readonly property int behind: commits.length
    readonly property bool checking: proc.running

    function check() { if (!proc.running && !pulling) proc.running = true; }
    // From the button: also stops showing the last update's result
    function checkAgain() { clearResult(); check(); }
    function clearResult() {
        if (!run || seen.clearedRun === run.started) return;
        seen.clearedRun = run.started;
        seenFile.writeAdapter();
    }

    // ---- update: scripts/system/shell-update.sh runs apart, because new files reload the shell and the
    // reload kills its processes. Its progress (steps, last log line, result) comes through a JSON ----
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
    // Result of the last one, until checking or updating by hand ("" = nothing to show)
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
    // When done: check again (pending commits, local changes)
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
    // While running: re-read the state (in case a change notice is missed) and confirm the process is alive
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
        // Line 1: shell files in git, local changes; then the commits still to pull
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

    // The last notified commit is remembered so the notice isn't repeated after every check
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
