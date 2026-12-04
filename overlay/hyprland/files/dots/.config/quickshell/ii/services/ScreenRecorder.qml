pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

/**
 * Grabación de pantalla en curso (wf-recorder). Sin polling: scripts/videos/record.sh avisa por IPC
 * (`qs -c ii ipc call recorder refresh`) al empezar y al terminar; al cargar se revisa una vez.
 */
Singleton {
    id: root

    property bool recording: false
    property real startedAt: 0
    property int elapsedSeconds: 0

    function refresh() {
        checkProc.running = true;
    }

    // SIGINT: wf-recorder cierra el mp4 bien. record.sh, que esperaba a wf-recorder, avisa al terminar.
    function stop() {
        Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]);
    }

    function formatElapsed(seconds) {
        const m = Math.floor(seconds / 60);
        const s = seconds % 60;
        return `${m}:${s < 10 ? "0" : ""}${s}`;
    }

    Component.onCompleted: refresh()

    // Segundos desde que arrancó el wf-recorder más antiguo; vacío = no hay ninguno.
    Process {
        id: checkProc
        command: ["bash", "-c", "ps -o etimes= -C wf-recorder | sort -n | tail -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const secs = parseInt(text.trim());
                root.recording = !isNaN(secs);
                root.startedAt = root.recording ? Date.now() - secs * 1000 : 0;
                root.elapsedSeconds = root.recording ? secs : 0;
            }
        }
    }

    Timer {
        running: root.recording
        repeat: true
        interval: 1000
        onTriggered: root.elapsedSeconds = Math.floor((Date.now() - root.startedAt) / 1000)
    }

    IpcHandler {
        target: "recorder"

        function refresh(): void {
            root.refresh();
        }

        function stop(): void {
            root.stop();
        }
    }
}
