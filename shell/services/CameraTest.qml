pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// La prueba de Settings → Camera. Abrir y cerrar la cámara tarda ~1 s (la Kiyo) y Qt Multimedia lo hace en el
// hilo de la interfaz, que se congelaba: la abre un ffmpeg aparte, que deja el último cuadro (MJPG tal cual, sin
// recodificar) en un archivo en memoria, y la página lo muestra cargándolo en segundo plano.
Singleton {
    id: root
    // Lo que pidió el usuario: es lo que muestra la página
    property bool wanted: false
    property string node: ""               // /dev/videoN
    property size size: Qt.size(1280, 720)
    property bool mjpeg: true              // si no, se pide YUYV y ffmpeg lo pasa a JPG
    property int fps: 0                    // cuadros por segundo que manda la cámara (medido)
    readonly property bool running: capture.running
    readonly property string file: Quickshell.env("XDG_RUNTIME_DIR") + "/shell-camera-test.jpg"
    property bool reopenPending: false
    property bool stopping: false
    signal failed(string text)

    function start(node, width, height, mjpeg) { root.node = node; size = Qt.size(width, height); root.mjpeg = mjpeg; wanted = true; sync(); }
    function stop() { wanted = false; sync(); }
    // Otra resolución o HDR (la cámara lo toma al empezar a transmitir): se cierra y se vuelve a abrir
    function restart(width, height, mjpeg) {
        if (width) { size = Qt.size(width, height); root.mjpeg = mjpeg; }
        if (!wanted) return;
        reopenPending = true;
        sync();
    }
    function sync() {
        if (capture.running && (!wanted || reopenPending)) { stopping = true; capture.running = false; }
        else if (!capture.running && wanted) { reopenPending = false; stopping = false; capture.running = true; }
    }

    property int lastFrame: 0
    property double lastTime: 0
    Process {
        id: capture
        command: ["ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", "-y",
            "-f", "v4l2", "-input_format", root.mjpeg ? "mjpeg" : "yuyv422", "-video_size", `${root.size.width}x${root.size.height}`, "-framerate", "60",
            "-i", root.node, ...(root.mjpeg ? ["-c:v", "copy", "-bsf:v", "mjpeg2jpeg"] : ["-c:v", "mjpeg", "-q:v", "4"]),
            "-f", "image2", "-update", "1", "-atomic_writing", "1", "-progress", "pipe:1", "-stats_period", "0.5", root.file]
        stdout: SplitParser {
            onRead: line => {
                if (!line.startsWith("frame=")) return;
                const n = parseInt(line.slice(6)), now = Date.now();
                if (root.lastTime && n >= root.lastFrame) root.fps = Math.round((n - root.lastFrame) * 1000 / (now - root.lastTime));
                root.lastFrame = n; root.lastTime = now;
            }
        }
        stderr: StdioCollector { id: errors }
        onRunningChanged: if (running) { root.fps = 0; root.lastFrame = 0; root.lastTime = 0; }
        onExited: code => {
            root.fps = 0;
            // No queda la última imagen de la cámara en disco
            Quickshell.execDetached(["rm", "-f", root.file]);
            if (code !== 0 && !root.stopping && root.wanted) {
                root.wanted = false;
                root.failed(errors.text.trim().split("\n").pop() || "The camera could not start");
            }
            root.sync();
        }
    }
}
