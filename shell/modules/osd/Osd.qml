import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.common.widgets
import qs.services

// Píldora de volumen/brillo abajo al centro del monitor enfocado.
Scope {
    FocusedScreen { id: fs; shown: Osd.visible }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            // Abierto y ya creado (para que las animaciones de entrada corran al crearse)
            property bool ready: false
            readonly property bool open: Osd.visible && ready
            Component.onCompleted: ready = true
            screen: fs.screen
            anchors.bottom: true
            margins.bottom: Theme.s(90)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:osd"
            color: "transparent"
            implicitWidth: Theme.s(300)
            implicitHeight: Theme.s(52)
            mask: Region {}

            readonly property string icon: Osd.kind === "brightness" ? "light_mode"
                : Osd.kind === "mic" ? (Osd.muted ? "mic_off" : "mic")
                : Osd.muted || Osd.value === 0 ? "volume_off" : Osd.value < 0.4 ? "volume_down" : "volume_up"

            Rectangle {
                id: pill
                anchors.fill: parent
                radius: Theme.radiusCard
                color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.95)
                border.width: 1
                border.color: Theme.line
                opacity: win.open ? 1 : 0
                scale: win.open || Theme.reduceMotion ? 1 : 0.92
                Behavior on opacity { NumberAnimation { duration: win.open ? 150 : 250 } }
                Behavior on scale { Anim { duration: 250 } }

                Icon {
                    id: ic
                    x: Theme.s(16); anchors.verticalCenter: parent.verticalCenter
                    text: win.icon; fill: true; size: Theme.s(22)
                    color: Osd.muted ? Theme.error : Theme.primary
                }
                Rectangle {
                    id: track
                    anchors { left: ic.right; leftMargin: Theme.s(14); right: val.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                    height: Theme.s(6); radius: height / 2
                    color: Theme.layer4
                    Rectangle {
                        width: parent.width * Math.min(1, Osd.value)
                        height: parent.height; radius: parent.radius
                        color: Osd.muted ? Theme.textDim : Theme.primary
                        Behavior on width { Anim { duration: 180 } }
                    }
                }
                Label {
                    id: val
                    anchors { right: parent.right; rightMargin: Theme.s(16); verticalCenter: parent.verticalCenter }
                    width: Theme.s(30); horizontalAlignment: Text.AlignRight
                    text: Osd.muted ? "–" : Math.round(Osd.value * 100)
                    color: Theme.textHi; font.weight: Font.Medium
                }
            }
        }
    }
}
