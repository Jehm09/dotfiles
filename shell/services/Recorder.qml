pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Grabación de pantalla en curso (wf-recorder, lanzado por los scripts de siempre) y la región que graba.
Singleton {
    id: root
    property bool recording: false
    property int seconds: 0
    // Región que se graba, en coordenadas lógicas del escritorio (de --geometry "X,Y WxH"); null = pantalla entera
    property var region: null

    function stop() { Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]); }

    Process {
        id: probe
        // "segundos|comando" del wf-recorder más nuevo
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

    // record.sh avisa al empezar y al terminar; por si wf-recorder se lanzó de otra forma, una consulta cada 30 s
    // (antes era cada 3 s: 5 procesos por consulta, todo el día). Entre consultas el contador avanza solo.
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
