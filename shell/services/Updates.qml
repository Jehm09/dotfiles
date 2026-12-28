pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// System update through the dotfiles repo's `setup update system`: pending packages (repos + AUR),
// Arch news, pending reboot, .pacnew and Secure Boot with --status; the run goes in the background
// (--background) with the sudo password checked here, and its progress is read from system-update.json.
// Used by the bar indicator and Settings → Update.
Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string lastRunFile: Paths.state + "/dotfiles/system-update.json"
    readonly property string runLockFile: runtimeDir + "/dotfiles-system-update.lock"
    // system-update.sh looks for it during the power off/reboot countdown
    readonly property string cancelPowerFile: runtimeDir + "/dotfiles-system-update.cancel-power"

    // The shell lives in <repo>/shell: the repo is the folder above (resolved, ~/.config/... is a symlink)
    property string repoDir: ""
    readonly property string setupPath: repoDir ? repoDir + "/setup" : ""
    property var status: null
    property string error: ""
    property var lastRun: null
    property bool lockAlive: false
    property string authState: "idle"      // idle | checking | wrong | failed
    property string pendingThen: ""        // "" | poweroff | reboot | windows
    property string passFile: ""
    property string password: ""
    signal launched()
    // A status check ended (ok or not)
    signal checked()

    readonly property bool checking: statusProc.running
    property bool starting: false
    property real launchedAt: 0
    // The state file says "running" forever if the process died midway: the lock wins
    readonly property bool running: lastRun?.state === "running" && lockAlive
    readonly property int powerAt: lastRun?.powerAt ?? 0
    readonly property bool powerPending: powerAt > 0 && lockAlive
    property int powerSecondsLeft: 0
    property bool powerCancelled: false
    // Read straight from lastRun: through running/powerPending it blinked false for one notification when the run
    // went from "running" to the countdown (one binding updated before the other), and the session menu left
    readonly property bool busy: starting || (lockAlive && (lastRun?.state === "running" || (lastRun?.powerAt ?? 0) > 0))
    readonly property string currentStep: lastRun?.state === "running" ? (lastRun?.step ?? "") : ""
    readonly property var steps: lastRun?.state === "running" ? (lastRun?.steps ?? []) : []
    readonly property int stepIndex: steps.indexOf(currentStep)
    property string logTail: ""

    readonly property var repoPackages: status?.repo?.packages ?? []
    readonly property var aurPackages: status?.aur?.packages ?? []
    readonly property int count: repoPackages.length + aurPackages.length
    // Only with both checks fine: if one failed (no network) it's unknown and updating is allowed
    readonly property bool upToDate: (status?.repo?.checked ?? false) && (status?.aur?.checked ?? false) && count === 0
    readonly property var news: status?.news ?? []
    readonly property var rebootReasons: status?.rebootReasons ?? []
    readonly property var pacnew: status?.pacnew ?? []
    readonly property var unsignedBootFiles: status?.secureBoot?.unsigned ?? []
    readonly property var ignored: status?.ignored ?? []
    readonly property bool packageManagerRunning: status?.packageManagerRunning ?? false

    function refresh() {
        if (!setupPath || statusProc.running) return;
        error = "";
        statusProc.running = true;
    }
    function resetAuth() { if (!authProc.running) authState = "idle"; }

    // Check the password with sudo before launching: an error gets fixed in the box
    function startUpdate(then, pass) {
        if (!setupPath || running || authProc.running) return;
        pendingThen = then ?? "";
        passFile = `${runtimeDir}/dotfiles-sudo-${Date.now()}`;
        password = pass;
        authState = "checking";
        authProc.stdinEnabled = true;
        authProc.running = true;
    }
    // No terminal and detached from the shell: keeps going if Settings closes or the shell reloads
    function launchRun() {
        const args = [setupPath, "update", "system", "--background", "--sudo-pass-file", passFile];
        if (pendingThen) args.push("--then", pendingThen);
        Quickshell.execDetached(["setsid", "-f", "bash", "-c", 'exec "$@" >/dev/null 2>&1 </dev/null', "bash", ...args]);
        logTail = "";
        launchedAt = Date.now();
        powerCancelled = false;
        starting = true;
        startingTimeout.restart();
        passFileCleanup.restart();
    }
    function cancelPower() {
        if (!busy) return;
        Quickshell.execDetached(["touch", cancelPowerFile]);
        powerCancelled = true;
    }
    function openLog() {
        if (lastRun?.log) Quickshell.execDetached([Config.options.launcher.terminal, "--title", "System update log", "less", "-R", "+G", lastRun.log]);
    }
    function mergePacnew() {
        Quickshell.execDetached([Config.options.launcher.terminal, "--hold", "--title", "pacdiff", "sudo", "pacdiff"]);
    }

    Process {
        running: true
        command: ["realpath", Quickshell.shellPath("") + "/.."]
        stdout: StdioCollector { onStreamFinished: { root.repoDir = text.trim(); root.refresh(); } }
    }

    // Adding or removing an IgnorePkg changes the pending list
    FileView { path: "/etc/pacman.conf"; watchChanges: true; onFileChanged: root.refresh() }

    FileView {
        path: root.lastRunFile
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const wasActive = root.lastRun?.state === "running" || (root.lastRun?.powerAt ?? 0) > 0;
                root.lastRun = JSON.parse(text());
                // A run that fails instantly (preflight) ends before the lock is seen
                if (root.starting && root.lastRun.state !== "running" && Date.parse(root.lastRun.started) >= root.launchedAt - 5000)
                    root.starting = false;
                if (root.lastRun.state === "running" || (root.lastRun.powerAt ?? 0) > 0) lockProc.running = true;
                // Run (or its countdown) over: the pending list changed
                else if (wasActive) root.refresh();
            } catch (e) { root.lastRun = null; }
        }
        onLoadFailed: root.lastRun = null
    }

    Process {
        id: statusProc
        command: [root.setupPath, "update", "system", "--status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.status = JSON.parse(text); }
                catch (e) { root.error = "Couldn't read the update status"; }
                root.checked();
            }
        }
        // Listeners may get checked() twice on a failure (output and exit): they only act on the first
        onExited: code => { if (code !== 0) { root.error = `Status check failed (exit code ${code})`; root.checked(); } }
    }

    // The password goes in through stdin only: sudo -k checks it and it's left in a 0600 file in
    // $XDG_RUNTIME_DIR that the script moves and deletes at start. exit 3 = wrong
    Process {
        id: authProc
        command: ["bash", "-c",
            'IFS= read -r pw; printf "%s\\n" "$pw" | sudo -k -S -p "" -v 2>/dev/null || exit 3; umask 077; printf "%s" "$pw" > "$1"',
            "bash", root.passFile]
        onRunningChanged: {
            if (!running) return;
            write(root.password + "\n");
            root.password = "";
            stdinEnabled = false;
        }
        onExited: code => {
            if (code === 0) { root.authState = "idle"; root.launchRun(); root.launched(); }
            else root.authState = code === 3 ? "wrong" : "failed";
        }
    }
    // If the script never started, the password file doesn't stay around
    Timer { id: passFileCleanup; interval: 60000; onTriggered: Quickshell.execDetached(["rm", "-f", "--", root.passFile]) }

    // flock -n fails while a run holds the lock
    Process {
        id: lockProc
        command: ["flock", "-n", root.runLockFile, "true"]
        onExited: code => { root.lockAlive = code !== 0; if (root.lockAlive) root.starting = false; }
    }
    Timer { interval: 5000; repeat: true; running: root.lastRun?.state === "running" || root.powerAt > 0; onTriggered: lockProc.running = true }
    Timer { id: startingTimeout; interval: 20000; onTriggered: root.starting = false }
    Timer {
        interval: 250; repeat: true; running: root.powerPending; triggeredOnStart: true
        onTriggered: root.powerSecondsLeft = Math.max(0, Math.ceil(root.powerAt - Date.now() / 1000))
    }

    // Last log line with text, without colors or pacman's bars (\r)
    Process {
        id: tailProc
        command: ["bash", "-c", 'tail -c 4096 -- "$1" | tr "\\r" "\\n" | sed "s/\\x1b\\[[0-9;]*[A-Za-z]//g" | grep -v "^[[:space:]]*$" | tail -n 1', "bash", root.lastRun?.log ?? ""]
        stdout: StdioCollector { onStreamFinished: root.logTail = text.trim() }
    }
    Timer { interval: 1000; repeat: true; running: root.running && !!root.lastRun?.log; triggeredOnStart: true
        onTriggered: if (!tailProc.running) tailProc.running = true }

    // Periodic check (every 30 min)
    Timer { interval: 30 * 60000; repeat: true; running: root.setupPath !== ""; onTriggered: root.refresh() }
}
