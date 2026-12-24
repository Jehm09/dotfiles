pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The Settings → Camera test. Opening and closing the camera takes ~1 s (the Kiyo) and Qt Multimedia does it on the
// UI thread, which froze: a separate ffmpeg opens it and writes the last frame (MJPG as is, no re-encoding)
// to an in-memory file, and the page shows it by loading it in the background.
Singleton {
    id: root
    // What the user asked for: it's what the page shows
    property bool wanted: false
    property string node: ""               // /dev/videoN
    property size size: Qt.size(1280, 720)
    property bool mjpeg: true              // otherwise ask for YUYV and ffmpeg converts it to JPG
    property int fps: 0                    // frames per second the camera sends (measured)
    readonly property bool running: capture.running
    readonly property string file: Quickshell.env("XDG_RUNTIME_DIR") + "/shell-camera-test.jpg"
    property bool reopenPending: false
    property bool stopping: false
    signal failed(string text)

    function start(node, width, height, mjpeg) { root.node = node; size = Qt.size(width, height); root.mjpeg = mjpeg; wanted = true; sync(); }
    function stop() { wanted = false; sync(); }
    // Another resolution or HDR (the camera takes it when it starts streaming): close and reopen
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
            // Don't leave the camera's last image on disk
            Quickshell.execDetached(["rm", "-f", root.file]);
            if (code !== 0 && !root.stopping && root.wanted) {
                root.wanted = false;
                root.failed(errors.text.trim().split("\n").pop() || "The camera could not start");
            }
            root.sync();
        }
    }
}
