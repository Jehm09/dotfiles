pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Settings → Camera: prenderla/apagarla (sin contraseña), probarla en vivo, avisos de uso e historial.
// El estado y quién la usa vienen de Webcam (shellctl camera watch).
Page {
    id: page
    title: "Camera"
    description: "Test your webcam and turn it off when you don't want it used."
    readonly property var opts: Config.options.camera
    property string selectedId: ""
    readonly property var cam: Webcam.cameras.find(c => c.id === selectedId) ?? Webcam.cameras[0] ?? null
    function usersOf(c) { return c ? Webcam.users.filter(u => u.cam === c.id) : []; }
    readonly property var others: usersOf(cam).filter(u => !u.shell)
    // La prueba la hace CameraTest en un proceso aparte (abrir/cerrar la cámara no congela Settings)
    readonly property bool testing: CameraTest.wanted
    readonly property bool canTest: !!cam && cam.enabled && others.length === 0
    onCanTestChanged: if (!canTest) CameraTest.stop()
    onTestingChanged: if (!testing) realSize = Qt.size(0, 0)
    // Desde el clic hasta el primer cuadro (mockup 21): ruedita y "Cancel"; si no arranca, el motivo en el mismo recuadro
    readonly property bool starting: testing && (CameraTest.fps === 0 || realSize.width === 0)
    property string testError: ""
    function startTest() {
        testError = "";
        if (!qtDevice) testError = "Qt Multimedia doesn't list this camera";
        else if (!qtFormat) testError = `This camera has no ${testHeight}p format`;
        else CameraTest.start(qtDevice.id, qtFormat.resolution.width, qtFormat.resolution.height, qtFormat.pixelFormat === 29);
    }
    Timer {
        interval: 10000; running: page.starting
        onTriggered: { CameraTest.stop(); page.testError = "The camera didn't send any image in 10 s"; }
    }
    function restartTest() { realSize = Qt.size(0, 0); if (qtFormat) CameraTest.restart(qtFormat.resolution.width, qtFormat.resolution.height, qtFormat.pixelFormat === 29); }
    onQtFormatChanged: restartTest()
    Connections { target: page.opts; function onHdrChanged() { page.restartTest(); } }
    Connections { target: CameraTest; function onFailed(text) { page.testError = text; } }
    Component.onDestruction: CameraTest.stop()
    // Tamaño de los cuadros que de verdad llegan
    property size realSize: Qt.size(0, 0)

    // Formatos de la cámara (Qt Multimedia solo los lista; su id es el /dev/videoN); MJPG si lo tiene
    MediaDevices { id: devices }
    readonly property var qtDevice: cam ? (Array.from(devices.videoInputs).find(d => cam.nodes.includes(String(d.id))) ?? null) : null
    // La altura guardada, o si esta cámara no la tiene (p. ej. 1080 en una de 720p), la mayor que no la pase
    readonly property int testHeight: heights.includes(opts.testHeight) ? opts.testHeight
        : (heights.filter(h => h <= opts.testHeight).pop() ?? heights[heights.length - 1] ?? opts.testHeight)
    readonly property var qtFormat: {
        if (!qtDevice) return null;
        const fits = Array.from(qtDevice.videoFormats).filter(f => f.resolution.height === testHeight);
        // 29 = QVideoFrameFormat::Format_Jpeg (el enum no está expuesto en QML)
        return fits.find(f => f.pixelFormat === 29) ?? fits[0] ?? null;
    }
    readonly property var heights: qtDevice ? [...new Set(Array.from(qtDevice.videoFormats).map(f => f.resolution.height))].sort((a, b) => a - b) : [480, 720, 1080]

    function statusOf(c) {
        if (!c.enabled) return { text: "Off", icon: "videocam_off", color: Theme.textDim };
        const u = usersOf(c).filter(x => !x.shell);
        if (u.some(x => x.system)) return { text: "In use by a system process", icon: "gpp_maybe", color: Theme.error };
        if (u.length) return { text: "In use by " + u.map(x => x.app).join(", "), icon: "radio_button_checked", color: Theme.warn };
        return { text: "On", icon: "check_circle", color: Theme.ok };
    }
    function when(t) {
        const d = new Date(t), now = new Date();
        const time = Qt.formatTime(d, "hh:mm");
        const midnight = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
        const days = Math.round((midnight(now) - midnight(d)) / 86400000);
        return days === 0 ? "today " + time : days === 1 ? "yesterday " + time : Qt.formatDateTime(d, "MMM d hh:mm");
    }
    function lasted(ms) {
        const s = Math.max(1, Math.round(ms / 1000));
        if (s < 60) return s + " s";
        const m = Math.round(s / 60);
        return m < 60 ? m + " min" : `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")} min`;
    }

    // ---------- cámaras ----------
    Section {
        Notice { visible: Webcam.cameras.length === 0; width: parent.width; icon: "videocam_off"; text: "No camera connected" }
        Repeater {
            // Por cantidad (no la lista): cada actualización trae objetos nuevos y recrearía las filas, y el
            // interruptor saltaría sin animación
            model: Webcam.cameras.length
            delegate: Column {
                id: camItem
                required property int index
                readonly property var modelData: Webcam.cameras[index] ?? { id: "", name: "", enabled: false, nodes: [], users: [] }
                // Lo pedido mientras el sistema lo aplica (tarda ~1 s): el interruptor se mueve al instante
                property var wanted: undefined
                readonly property bool enabledNow: modelData.enabled
                onEnabledNowChanged: if (enabledNow === wanted) wanted = undefined
                Timer { running: camItem.wanted !== undefined; interval: 8000; onTriggered: camItem.wanted = undefined }
                Connections { target: Webcam; function onErrorChanged() { if (Webcam.error) camItem.wanted = undefined; } }
                readonly property var status: page.statusOf(modelData)
                width: parent.width
                Item {
                    width: parent.width; height: Theme.s(64)
                    Rectangle { visible: camItem.index > 0; width: parent.width; height: 1; color: Theme.line }
                    Rectangle {
                        id: tile
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.s(40); height: width; radius: Theme.radiusControl
                        color: Theme.layer3
                        Icon { anchors.centerIn: parent; text: camItem.modelData.enabled ? "videocam" : "videocam_off"; size: Theme.s(20); color: Theme.textDim }
                    }
                    Column {
                        anchors { left: tile.right; leftMargin: Theme.s(12); right: chip.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(2)
                        Label { text: camItem.modelData.name; color: Theme.textHi; font.pixelSize: Theme.s(13.5); font.weight: Font.DemiBold }
                        Label {
                            readonly property var dev: Array.from(devices.videoInputs).find(d => camItem.modelData.nodes.includes(String(d.id)))
                            readonly property var best: dev ? Array.from(dev.videoFormats).reduce((a, f) => f.resolution.height > a.resolution.height || (f.resolution.height === a.resolution.height && f.maxFrameRate > a.maxFrameRate) ? f : a) : null
                            text: best ? `USB · up to ${best.resolution.width} × ${best.resolution.height} at ${Math.round(best.maxFrameRate)} fps` : "USB"
                            color: Theme.textDim; font.pixelSize: Theme.s(11.5)
                        }
                    }
                    Rectangle {
                        id: chip
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: chipRow.implicitWidth + Theme.s(16); height: Theme.s(24); radius: height / 2
                        color: Qt.rgba(camItem.status.color.r, camItem.status.color.g, camItem.status.color.b, 0.12)
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: Theme.s(5)
                            Icon { text: camItem.status.icon; size: Theme.s(14); color: camItem.status.color; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: camItem.status.text; color: camItem.status.color; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    MouseArea { anchors.fill: parent; visible: Webcam.cameras.length > 1; onClicked: page.selectedId = camItem.modelData.id }
                }
                SettingRow {
                    label: "Camera enabled"
                    description: "Off disconnects it from the system (every app), no password. The microphone keeps working. Stays off after restarting."
                    Switch {
                        checked: camItem.wanted ?? camItem.enabledNow
                        onToggled: { camItem.wanted = !checked; Webcam.setEnabled(camItem.modelData, camItem.wanted); }
                    }
                }
            }
        }
        SettingRow {
            visible: Webcam.cameras.some(c => c.hdr)
            label: "HDR"
            description: "Better with a bright window behind you, but the camera can't go above 30 fps. Off: up to 60 fps. Apps pick up the change the next time they turn the camera on."
            Switch { checked: page.opts.hdr; onToggled: page.opts.hdr = !page.opts.hdr }
        }
        SettingRow {
            visible: Webcam.cameras.length > 0
            label: "Steady frame rate"
            description: "Keeps the full fps (e.g. 60) even in low light, for every app; the image gets darker instead. Off: the camera slows down to brighten dark scenes."
            Switch { checked: page.opts.steadyFps; onToggled: page.opts.steadyFps = !page.opts.steadyFps }
        }
        Notice {
            visible: Webcam.error !== ""
            width: parent.width; icon: "error"; tone: Theme.error; text: Webcam.error
        }
        Item { width: 1; height: Theme.s(6) }
    }

    // ---------- prueba ----------
    Section {
        icon: "play_circle"; title: "Test"
        visible: !!page.cam
        Item { width: 1; height: Theme.s(10) }
        Rectangle {
            id: stage
            width: parent.width; height: width * 9 / 16
            radius: Theme.radiusCard
            color: Theme.layer2
            clip: true
            // El último cuadro que dejó ffmpeg, cargado en segundo plano en dos Image que se turnan (se muestra el
            // anterior hasta que el nuevo está listo). Cambiar resolución o HDR reinicia la prueba
            Item {
                id: preview
                anchors.fill: parent
                visible: page.testing
                transform: Scale { origin.x: preview.width / 2; xScale: page.opts.testMirror ? -1 : 1 }
                property int shown: 0              // qué Image está al frente
                property int n: 0
                Repeater {
                    id: frames
                    model: 2
                    Image {
                        id: frame
                        required property int index
                        anchors.fill: parent
                        z: preview.shown === index ? 1 : 0
                        asynchronous: true; cache: false
                        fillMode: Image.PreserveAspectCrop
                        onStatusChanged: if (status === Image.Ready) { preview.shown = index; page.realSize = sourceSize; }
                    }
                }
                Timer {
                    interval: 16; repeat: true
                    running: page.testing && CameraTest.fps > 0
                    onTriggered: {
                        const next = frames.itemAt(1 - preview.shown);
                        if (next.status !== Image.Loading) next.source = `file://${CameraTest.file}?${++preview.n}`;
                    }
                }
            }
            Column {
                anchors.centerIn: parent
                visible: !page.testing
                spacing: Theme.s(10)
                readonly property bool failed: page.testError !== "" && page.canTest
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: parent.failed ? "error" : !page.cam?.enabled ? "videocam_off" : page.others.length ? "no_photography" : "videocam"
                    size: Theme.s(34); color: parent.failed ? Theme.error : Theme.outline
                }
                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: parent.failed ? "Couldn't start the test" : !page.cam?.enabled ? "The camera is off" : page.others.length ? "Another app is using it — close it to test here" : "Not testing"
                    color: parent.failed ? Theme.textHi : Theme.textDim; font.weight: parent.failed ? Font.DemiBold : Font.Normal
                }
                Label {
                    visible: parent.failed
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, Theme.s(420)); horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    text: page.testError; color: Theme.error; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5)
                }
            }
            // Iniciando: hasta que llega el primer cuadro
            Rectangle {
                anchors.fill: parent
                visible: page.starting
                color: Theme.layer2
                Column {
                    anchors.centerIn: parent
                    spacing: Theme.s(8)
                    Spinner { anchors.horizontalCenter: parent.horizontalCenter; size: Theme.s(36); color: Theme.primary }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Starting the camera…"; color: Theme.textDim }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: `${page.cam?.name ?? ""} · ${CameraTest.size.width} × ${CameraTest.size.height} ${CameraTest.mjpeg ? "MJPG" : "YUYV"}`
                        color: Theme.outline; font.pixelSize: Theme.s(11.5)
                    }
                }
            }
            LiveBadge { visible: page.testing && !page.starting; x: Theme.s(12); y: Theme.s(12) }
            Rectangle {
                visible: page.testing && !page.starting
                anchors { right: parent.right; top: parent.top; margins: Theme.s(12) }
                width: info.implicitWidth + Theme.s(16); height: Theme.s(22); radius: height / 2
                color: Qt.rgba(0, 0, 0, 0.45)
                Label {
                    id: info
                    anchors.centerIn: parent
                    text: `${page.realSize.width} × ${page.realSize.height} · ${CameraTest.fps} fps`
                    color: "white"; font.pixelSize: Theme.s(11)
                }
            }
        }
        Item {
            width: parent.width; height: Theme.s(52)
            ActionButton {
                anchors.verticalCenter: parent.verticalCenter
                primary: !page.starting
                enabled: page.canTest; opacity: enabled ? 1 : 0.45
                icon: page.starting ? "close" : page.testing ? "stop" : page.testError ? "refresh" : "play_arrow"
                text: page.starting ? "Cancel" : page.testing ? "Stop" : page.testError ? "Try again" : "Start test"
                onClicked: { Webcam.error = ""; page.testing ? CameraTest.stop() : page.startTest(); }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(8)
                Segmented {
                    options: page.heights.map(h => ({ value: h, label: h + "p" }))
                    value: page.testHeight
                    onPicked: v => page.opts.testHeight = v
                }
                Segmented {
                    options: [{ value: true, label: "Mirror", icon: "flip" }]
                    value: page.opts.testMirror
                    onPicked: page.opts.testMirror = !page.opts.testMirror
                }
            }
        }
    }

    // ---------- privacidad ----------
    Section {
        icon: "shield"; title: "Privacy"
        SettingRow {
            divider: false
            label: "Show in the bar while in use"
            description: "Green camera next to the mic icon, with the app that has it open"
            Switch { checked: page.opts.showInBar; onToggled: page.opts.showInBar = !page.opts.showInBar }
        }
        SettingRow {
            label: "Notify when it turns on"
            description: "A notification each time an app starts using it"
            Switch { checked: page.opts.notify; onToggled: page.opts.notify = !page.opts.notify }
        }
    }

    // ---------- historial ----------
    Section {
        id: recent
        icon: "history"; title: "Recent use"; subtitle: `last ${Webcam.keepDays} days`
        readonly property var rows: Webcam.users.map(u => Object.assign({ running: true }, u)).concat(Array.from(Webcam.history)).slice(0, page.opts.historyShown)
        actions: [
            Label { anchors.verticalCenter: parent?.verticalCenter; text: "Show"; color: Theme.textDim },
            Segmented { options: [5, 10, 15].map(n => ({ value: n, label: String(n) }))
                value: page.opts.historyShown; onPicked: v => page.opts.historyShown = v }
        ]
        Label {
            visible: recent.rows.length === 0
            width: parent.width; topPadding: Theme.s(14); bottomPadding: Theme.s(14)
            text: "Nothing has used the camera yet"; color: Theme.textDim
        }
        Repeater {
            model: recent.rows
            delegate: Item {
                id: entry
                required property var modelData
                required property int index
                width: parent.width; height: Theme.s(38)
                Rectangle { visible: entry.index > 0; width: parent.width; height: 1; color: Theme.line }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.55
                    spacing: Theme.s(6)
                    Label {
                        text: entry.modelData.app
                        color: entry.modelData.system ? Theme.error : Theme.textHi
                        font.weight: Font.Medium
                    }
                    Label {
                        text: entry.modelData.shell ? "· test in Settings" : entry.modelData.system ? "" : entry.modelData.pid ? "· pid " + entry.modelData.pid : ""
                        color: Theme.textDim
                    }
                }
                Label {
                    x: parent.width * 0.58; anchors.verticalCenter: parent.verticalCenter
                    text: entry.modelData.running ? "now" : page.when(entry.modelData.start)
                    color: Theme.textDim
                }
                Label {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    text: entry.modelData.running ? "running" : page.lasted(entry.modelData.end - entry.modelData.start)
                    color: Theme.textDim
                }
            }
        }
    }
}
