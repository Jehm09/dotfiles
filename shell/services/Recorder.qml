pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Screen recording in progress (wf-recorder, started by the scripts) and the region it records.
Singleton {
    id: root
    property bool recording: false
    property int seconds: 0
    // Recorded region, in the desktop's logical coordinates (from --geometry "X,Y WxH"); null = whole screen
    property var region: null

    function stop() { Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]); }

    Process {
        id: probe
        // "seconds|command" of the newest wf-recorder
        command: ["bash", "-c", "ps -o etimes=,args= -C wf-recorder | sort -n | head -1 | sed -E 's/^ *([0-9]+) /\\1|/'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                root.recording = t !== "";
                const [secs, args] = t.split("|");
                root.seconds = t === "" ? 0 : Number(secs);
                const g = /(?:--geometry|-g)[ =]+"?(-?\d+),(-?\d+) (\d+)x(\d+)/.exec(args ?? "");
                const r = g ? { x: +g[1], y: +g[2], w: +g[3], h: +g[4] } : null;
                if (JSON.stringify(r) !== JSON.stringify(root.region)) root.region = r;
            }
        }
    }

    // record.sh notifies at start and end; in case wf-recorder was started some other way, one check every 30 s.
    // Between checks the counter advances by itself.
    function refresh() { if (!probe.running) probe.running = true; }
    GlobalShortcut { name: "recorderRefresh"; description: "Screen recording started or stopped (record.sh)"; onPressed: root.refresh() }
    IpcHandler { target: "recorder"; function refresh(): void { root.refresh(); } }
    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: probe.running = true
    }
    Timer {
        interval: 1000
        running: root.recording
        repeat: true
        onTriggered: root.seconds++
    }
}
