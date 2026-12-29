pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Disk health (Settings → Disks). A system timer reads it as root (scripts/system/disk_health.py, daily
// and at boot) and writes /var/lib/shell/disk-health.json; here that file is only read, with a notice when a
// disk gets worse. Nothing runs in the background in the session.
Singleton {
    id: root
    readonly property string script: Paths.scripts + "/system/disk_health.py"
    readonly property string dataFile: "/var/lib/shell/disk-health.json"
    readonly property string timerFile: "/etc/systemd/system/shell-disk-health.timer"
    readonly property string notifiedFile: Paths.shellState + "/disk-health-notified.json"

    property var data: null
    property var roles: ({})
    property bool installed: false
    property bool checking: false
    property string installError: ""
    readonly property bool installing: installProc.running
    readonly property var drives: data?.drives ?? []
    readonly property real checked: data?.checked ?? 0
    readonly property var rank: ({ ok: 0, watch: 1, failing: 2 })

    function roleOf(drive) { return roles[drive.serial]?.role ?? ""; }
    // { link, linkMax, read, write } in MB/s (scripts/system/drive_specs.py)
    function speedOf(drive) { return roles[drive.serial] ?? {}; }
    function nameOf(drive) { return roles[drive.serial]?.name ?? drive.device.replace("/dev/", ""); }
    function load() {}   // shell.qml calls it at startup so the notice works without opening Settings

    function checkNow() {
        if (!installed || checking) return;
        checking = true;
        checkTimeout.restart();
        Quickshell.execDetached(["systemctl", "start", "--no-block", "shell-disk-health.service"]);
    }
    function refreshRoles() { rolesProc.running = true; }

    // on: installs the service (and smartmontools if missing); the password goes in through stdin only; exit 3 = wrong
    property string installPass: ""
    function setInstalled(on, pass) {
        if (installProc.running) return;
        installError = "";
        installPass = pass;
        installProc.command = ["bash", "-c",
            'IFS= read -r pw; printf "%s\\n" "$pw" | sudo -k -S -p "" -v 2>/dev/null || exit 3; printf "%s\\n" "$pw" | sudo -S -p "" -- python3 -B "$1" "$2"',
            "bash", script, on ? "install" : "uninstall"];
        installProc.stdinEnabled = true;
        installProc.running = true;
    }

    FileView {
        id: dataView
        path: root.dataFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { root.data = JSON.parse(text()); } catch (e) { return; }
            root.checking = false;
            notifiedView.reload();
            root.warnIfWorse();
        }
    }

    // Last notified state per disk: only notify when it gets worse
    property var notified: ({})
    FileView {
        id: notifiedView
        path: root.notifiedFile
        printErrors: false
        blockLoading: true
        onLoaded: { try { root.notified = JSON.parse(text()); } catch (e) { root.notified = {}; } }
    }
    function warnIfWorse() {
        if (!data) return;
        const next = {}, worse = [];
        for (const d of drives) {
            next[d.serial] = d.state;
            if (Config.options.disks.warn && rank[d.state] > rank[notified[d.serial] ?? "ok"]) worse.push(d);
        }
        // A single notice: the worst disk (and how many more there are)
        worse.sort((a, b) => rank[b.state] - rank[a.state]);
        const d = worse[0];
        if (d) {
            const failing = d.state === "failing";
            const title = (failing ? `${d.model} says it's failing`
                : d.newErrors > 0 ? `${d.model} reported ${d.newErrors} new error${d.newErrors === 1 ? "" : "s"}`
                : d.lowSpare ? `${d.model} is running low on spare blocks` : `${d.model} passed ${d.used} % of its life`)
                + (worse.length > 1 ? ` (+${worse.length - 1} more)` : "");
            const body = failing ? "The drive itself reports a critical warning. Copy what matters off it now."
                : "It still works. Settings → Disks shows what changed; check your important files are somewhere else too.";
            notifyProc.command = ["notify-send", "-a", "Disks", "-i", failing ? "dialog-warning" : "drive-harddisk",
                "-u", failing ? "critical" : "normal", "-A", "open=Open Disks", title, body];
            notifyProc.running = true;
        }
        if (JSON.stringify(next) === JSON.stringify(notified)) return;
        notified = next;
        notifiedView.setText(JSON.stringify(next));
    }
    Process {
        id: notifyProc
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "open") GlobalState.openSettings("disks") }
    }

    Process {
        id: rolesProc
        command: ["python3", "-B", root.script, "roles"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { root.roles = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: installCheck
        command: ["test", "-f", root.timerFile]
        running: true
        onExited: code => root.installed = code === 0
    }
    Process {
        id: installProc
        onRunningChanged: {
            if (!running) return;
            write(root.installPass + "\n");
            root.installPass = "";
            stdinEnabled = false;
        }
        onExited: code => {
            root.installError = code === 0 ? "" : code === 3 ? "Wrong password" : `Couldn't change it (exit code ${code})`;
            installCheck.running = true;
            if (code === 0) { root.checking = true; checkTimeout.restart(); }
        }
    }
    Timer { id: checkTimeout; interval: 60000; onTriggered: root.checking = false }
    // The file may not exist yet (first read): keep checking meanwhile
    Timer { interval: 3000; repeat: true; running: root.checking; onTriggered: dataView.reload() }
}
