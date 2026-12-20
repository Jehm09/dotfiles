pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.modules.settings.widgets

// Encuadre redondo de tu foto (mockup 19): el mismo círculo que la pantalla del cooler, con cómo se ve en el
// bloqueo, Settings y polkit. scripts/user/picture.sh la deja en 512 × 512 (un GIF sigue siendo GIF).
Modal {
    id: root
    property string path
    property real srcW: 0
    property real srcH: 0
    property var pending: null          // encuadre anterior, para volver a ajustarlo
    property alias crop: stage.crop

    icon: "account_circle"; title: "Your picture"
    subtitle: path ? `${path.split("/").pop()}${srcW ? ` · ${srcW} × ${srcH}` : ""}` : ""
    cardWidth: Theme.s(820)

    function openFor(p, c) {
        path = p; srcW = 0; srcH = 0; pending = c ?? null;
        stage.reset();
        probe.running = true;
        open = true;
    }

    Process {
        id: probe
        command: ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "json", root.path]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const st = JSON.parse(text).streams[0];
                    root.srcW = st.width; root.srcH = st.height;
                    stage.restore(root.pending);
                } catch (e) {}
            }
        }
    }
    Process {
        id: save
        command: [Paths.scripts + "/user/picture.sh", "set", root.path, String(root.crop.x), String(root.crop.y), String(root.crop.size)]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const u = Config.options.user;
                    u.picture = JSON.parse(text).picture;
                    u.source = root.path;
                    u.crop = root.crop;
                    root.close();
                } catch (e) {}
            }
        }
    }

    Item {
        width: parent.width; height: Theme.s(300)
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
            width: Theme.s(290); spacing: Theme.s(12)
            Label { text: "Preview"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
            Row {
                spacing: Theme.s(14)
                Repeater {
                    model: [["Lock", 96], ["Settings", 34], ["Polkit", 24]]
                    Column {
                        id: prev
                        required property var modelData
                        anchors.bottom: parent?.bottom
                        spacing: Theme.s(6)
                        ClippingRectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Theme.s(prev.modelData[1]); height: width; radius: width / 2; color: Theme.layer3
                            LcdImage { anchors.fill: parent; playing: root.open; path: root.open ? root.path : ""; crop: root.crop }
                        }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: prev.modelData[0]; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                    }
                }
            }
            Column {
                width: parent.width; spacing: Theme.s(4); topPadding: Theme.s(8)
                Label { text: "Zoom"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                ValueSlider { value: stage.zoom * 100; from: 100; to: 300; stepSize: 1; suffix: "%"; onMoved: v => stage.zoom = v / 100 }
            }
            Label {
                width: parent.width; wrapMode: Text.Wrap; color: Theme.textDim; font.pixelSize: Theme.s(11.5)
                text: "Saved as a 512 × 512 copy (a GIF stays animated) and a still picture for other apps (~/.face)."
            }
        }
    }
    Row {
        anchors.right: parent.right
        spacing: Theme.s(8)
        ActionButton { text: "Cancel"; onClicked: root.close() }
        ActionButton {
            primary: true; icon: "check"; text: "Use this picture"
            spinning: save.running
            enabled: root.srcW > 0 && !save.running
            onClicked: save.running = true
        }
    }
}
