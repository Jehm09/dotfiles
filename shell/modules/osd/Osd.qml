import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.common.widgets
import qs.services

// Volume, mic and brightness at the bottom center of the focused monitor: the same thick level as the sidebar, lying down.
Scope {
    FocusedScreen { id: fs; shown: Osd.visible }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            // Open and already created (so entrance animations run on creation)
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
            implicitHeight: Theme.s(56)
            mask: Region {}

            readonly property string icon: Osd.kind === "brightness" ? "light_mode"
                : Osd.kind === "mic" ? (Osd.muted ? "mic_off" : "mic")
                : Osd.muted || Osd.value === 0 ? "volume_off" : Osd.value < 0.4 ? "volume_down" : "volume_up"

            Rectangle {
                id: pill
                readonly property int pad: Theme.s(8)
                anchors.fill: parent
                radius: height / 2
                color: Theme.bg
                border.width: 1
                border.color: Theme.line
                opacity: win.open ? 1 : 0
                scale: win.open || Theme.reduceMotion ? 1 : 0.94
                Behavior on opacity { NumberAnimation { duration: Theme.ms(win.open ? 150 : 250) } }
                Behavior on scale { Anim { duration: Theme.ms(250) } }

                Rectangle {
                    id: track
                    anchors { left: parent.left; leftMargin: pill.pad; right: val.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                    height: parent.height - pill.pad * 2; radius: height / 2
                    color: Theme.layer3
                    Rectangle {
                        // At least a circle: the icon is always on it
                        width: height + (parent.width - height) * Math.max(0, Math.min(1, Osd.value))
                        height: parent.height; radius: parent.radius
                        color: Osd.muted ? Theme.outlineDim : Theme.textHi
                        Behavior on width { Anim { duration: Theme.ms(180) } }
                        Behavior on color { ColorAnim {} }
                    }
                    Item {
                        width: parent.height; height: width
                        Icon { anchors.centerIn: parent; text: win.icon; fill: true; size: Theme.s(21); color: Osd.muted ? Theme.error : Theme.bg }
                    }
                }
                Label {
                    id: val
                    anchors { right: parent.right; rightMargin: Theme.s(18); verticalCenter: parent.verticalCenter }
                    width: Theme.s(30); horizontalAlignment: Text.AlignRight
                    text: Math.round(Osd.value * 100)
                    color: Osd.muted ? Theme.textDim : Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold
                }
            }
        }
    }
}
