pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Grabación de pantalla en curso (wf-recorder, lanzado por los scripts de siempre).
Singleton {
    id: root
    property bool recording: false
    property int seconds: 0

    function stop() { Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]); }

    Process {
        id: probe
        command: ["bash", "-c", "ps -o etimes= -C wf-recorder | sort -n | tail -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                root.recording = t !== "";
                root.seconds = t === "" ? 0 : Number(t);
            }
        }
    }

    // Se consulta cada 3 s; entre consultas el contador avanza solo.
    Timer {
        interval: 3000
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
