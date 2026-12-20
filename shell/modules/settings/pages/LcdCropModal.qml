pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Encuadrar la imagen de la pantalla del AIO (mockup 15 B): el círculo se arrastra sobre la imagen, el zoom lo
// achica, y en un GIF se elige qué parte usar (un GIF largo tiene que bajar mucho de calidad para entrar en 5 MB).
// La pantalla de la derecha muestra solo esa parte: ffmpeg saca un clip chico cada vez que cambia.
Modal {
    id: root
    property string path
    property var member: null
    property real srcW: 0
    property real srcH: 0
    property real duration: 0           // 0 = imagen fija
    property real start: 0              // parte del GIF que se usa, en segundos
    property real len: 0
    readonly property bool trimmed: duration > 0 && len < duration - 0.25

    icon: "crop"; title: "Cooler screen image"
    subtitle: path ? `${path.split("/").pop()}${srcW ? ` · ${srcW} × ${srcH}` : ""}${duration ? " · " + fmt(duration) : ""}` : ""
    cardWidth: Theme.s(880)

    property alias zoom: stage.zoom
    property alias crop: stage.crop

    function openFor(p, crop, clip) {
        path = p; srcW = 0; srcH = 0; duration = 0; start = 0; len = 0; stage.reset();
        pending = crop ?? null; pendingClip = clip ?? null; clipFile = "";
        probe.running = true;
        open = true;
    }
    property var pending: null          // encuadre y parte anteriores, para volver a ajustarlos
    property var pendingClip: null
    function setStart(v) { start = Math.max(0, Math.min(duration - len, v)); }
    function setLen(v) { len = Math.max(Math.min(1, duration), Math.min(duration, v)); start = Math.min(start, duration - len); }
    function fmt(s) { return `${Math.floor(s / 60)}:${String(Math.round(s % 60)).padStart(2, "0")}`; }
    // Calidad aproximada con la que entra en 5 MB (lighting.py decide la real): peso medido de un GIF de anime
    function fit(seconds) {
        const steps = [[480, 20], [480, 15], [400, 15], [360, 12], [320, 12], [280, 10], [240, 10], [240, 8], [200, 8], [160, 6]];
        return steps.find(st => 0.118 * seconds * st[0] * st[0] * st[1] <= 0.9 * 5 * 1048576) ?? steps[steps.length - 1];
    }

    Process {
        id: probe
        command: ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height,nb_frames:format=duration", "-of", "json", root.path]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text), st = j.streams[0];
                    root.srcW = st.width; root.srcH = st.height;
                    const d = parseFloat(j.format?.duration ?? "0");
                    root.duration = d > 0.5 && Number(st.nb_frames ?? 2) > 1 ? d : 0;
                    const k = root.pendingClip;
                    root.len = k?.len > 0 && k.len <= root.duration ? k.len : root.duration;
                    root.start = k?.start > 0 ? Math.min(k.start, root.duration - root.len) : 0;
                    stage.restore(root.pending);
                } catch (e) {}
            }
        }
    }

    // Vista previa de la parte elegida: un clip chico (360 px de alto) en dos archivos que se turnan
    property string clipFile: ""
    property int clipTurn: 0
    readonly property real clipK: srcH ? 360 / srcH : 1
    Timer { id: clipLater; interval: 500; onTriggered: if (root.open && root.trimmed) { clipProc.running = false; clipProc.out = `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/shell-lcd-clip-${root.clipTurn++ % 2}.gif`; clipProc.running = true; } }
    onStartChanged: clipLater.restart()
    onLenChanged: clipLater.restart()
    Process {
        id: clipProc
        property string out
        command: ["ffmpeg", "-v", "error", "-y", "-ss", String(root.start), "-t", String(root.len), "-i", root.path,
            "-vf", "scale=-2:360,fps=15,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse", out]
        onExited: code => { if (code === 0) root.clipFile = out; }
    }

    Item {
        width: parent.width; height: Math.max(Theme.s(360), sidePanel.implicitHeight)
        // ---------- imagen con el círculo ----------
        CropStage {
            id: stage
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: sidePanel.left; rightMargin: Theme.s(20) }
            path: root.open ? root.path : ""
            srcW: root.srcW; srcH: root.srcH; busy: probe.running
        }

        // ---------- cómo queda ----------
        Column {
            id: sidePanel
            anchors { right: parent.right; top: parent.top }
            width: Theme.s(290); spacing: Theme.s(14)
            ClippingRectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Theme.s(210); height: width; radius: width / 2
                color: "black"; border.width: Theme.s(9); border.color: "#1d1d24"
                rotation: Config.options.lighting.lcd.rotation
                LcdImage {
                    anchors.fill: parent; playing: root.open
                    readonly property bool clipped: root.trimmed && root.clipFile !== ""
                    path: !root.open ? "" : clipped ? root.clipFile : root.path
                    crop: !clipped || !root.srcW ? root.crop : { x: root.crop.x * root.clipK, y: root.crop.y * root.clipK, size: root.crop.size * root.clipK,
                        w: Math.round(root.srcW * root.clipK / 2) * 2, h: 360 }
                }
                Spinner { anchors.centerIn: parent; visible: clipProc.running; size: Theme.s(24); color: "white" }
            }
            Column {
                width: parent.width; spacing: Theme.s(4)
                Label { text: "Zoom"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                ValueSlider { value: root.zoom * 100; from: 100; to: 300; stepSize: 1; suffix: "%"; onMoved: v => stage.zoom = v / 100 }
            }
            Rectangle {
                visible: root.duration > 0
                width: parent.width; height: gifCol.implicitHeight + Theme.s(20); radius: Theme.radiusControl; color: Theme.layer2
                Column {
                    id: gifCol
                    x: Theme.s(12); y: Theme.s(10); width: parent.width - Theme.s(24); spacing: Theme.s(6)
                    Label {
                        width: parent.width; wrapMode: Text.Wrap; color: Theme.textDim; font.pixelSize: Theme.s(11.5); textFormat: Text.StyledText
                        readonly property var q: root.fit(root.len || root.duration)
                        text: `<b>GIF · ${root.fmt(root.duration)}</b> — the screen takes up to 5 MB, so ${root.trimmed ? `these ${root.len.toFixed(1)} s go` : "it goes"} at about <b>${q[0]} px · ${q[1]} fps</b>.`
                    }
                    Label { text: `Part · ${root.fmt(root.start)} – ${root.fmt(root.start + root.len)}`; color: Theme.textDim; font.pixelSize: Theme.s(12); topPadding: Theme.s(4) }
                    // Todo el GIF; el recuadro es la parte que se usa y se arrastra para elegir desde dónde
                    Rectangle {
                        id: track
                        width: parent.width; height: Theme.s(24); radius: Theme.s(6); color: Theme.layer3
                        Rectangle {
                            id: part
                            x: root.duration ? track.width * root.start / root.duration : 0
                            width: Math.max(Theme.s(10), root.duration ? track.width * root.len / root.duration : track.width)
                            height: parent.height; radius: parent.radius
                            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, partDrag.pressed ? 0.28 : 0.16)
                            border.width: Theme.s(2); border.color: Theme.primary
                            MouseArea {
                                id: partDrag
                                property real grabX
                                anchors.fill: parent; preventStealing: true
                                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                onPressed: m => grabX = m.x
                                onPositionChanged: m => root.setStart((part.x + m.x - grabX) / track.width * root.duration)
                            }
                        }
                        // Clic afuera del recuadro: lo centra ahí
                        MouseArea {
                            anchors.fill: parent; z: -1
                            onClicked: m => root.setStart(m.x / track.width * root.duration - root.len / 2)
                        }
                    }
                    Label { text: "Length"; color: Theme.textDim; font.pixelSize: Theme.s(12); topPadding: Theme.s(2) }
                    ValueSlider { value: root.len; from: Math.min(1, root.duration); to: Math.max(root.duration, 1); stepSize: 0.5; suffix: " s"; decimals: 1; onMoved: v => root.setLen(v) }
                }
            }
        }
    }
    Row {
        anchors.right: parent.right
        spacing: Theme.s(8)
        ActionButton { text: "Cancel"; onClicked: root.close() }
        ActionButton {
            primary: true; icon: "check"; text: "Use on the screen"
            enabled: root.srcW > 0 && !!root.member
            onClicked: {
                Lighting.setLcdImage(root.member.serial, root.member.channel, root.path, root.crop, root.trimmed ? { start: root.start, len: root.len } : null);
                root.close();
            }
        }
    }
}
