import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.common
import qs.services
import qs.common.widgets

// Música: aparece solo si hay algo sonando (o en pausa). Clic: reproductor completo.
Item {
    id: root
    readonly property string mode: Config.options.bar.mediaMode
    readonly property var player: Media.player
    readonly property bool show: !!player && mode !== "off"

    implicitHeight: Theme.s(28)
    implicitWidth: show ? chip.implicitWidth : 0
    visible: implicitWidth > 0
    readonly property bool shown: show
    clip: true
    Behavior on implicitWidth { Anim { duration: 400 } }

    BarButton {
        id: chip
        baseColor: Theme.layer2
        padding: Theme.s(8)
        spacing: Theme.s(7)
        active: pop.open
        opacity: root.show ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }

        ClippingRectangle {
            visible: root.mode === "chip"
            width: Theme.s(18); height: Theme.s(18); radius: Theme.s(4)
            color: Theme.layer3
            anchors.verticalCenter: parent.verticalCenter
            Image { anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
        }
        // Barras de ecualizador: se mueven solo mientras suena
        Row {
            spacing: Theme.s(2)
            height: Theme.s(11)
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: Theme.s(2); radius: Theme.s(1)
                    color: Theme.primary
                    anchors.bottom: parent.bottom
                    height: Theme.s(3)
                    SequentialAnimation on height {
                        running: root.player?.isPlaying ?? false
                        loops: Animation.Infinite
                        PauseAnimation { duration: index * 160 }
                        NumberAnimation { to: 11; duration: 420; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 3; duration: 420; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
        LiveBadge { visible: Media.live; small: true; anchors.verticalCenter: parent.verticalCenter }
        Label {
            visible: root.mode === "chip"
            text: [root.player?.trackTitle, root.player?.trackArtist].filter(Boolean).join(" · ")
            color: Theme.textHi
            width: Math.min(implicitWidth, Theme.s(200))
            anchors.verticalCenter: parent.verticalCenter
        }
        onClicked: pop.open = !pop.open
    }

    BarPopup {
        id: pop
        anchorItem: root
        centered: true
        padding: Theme.s(12)
        Column {
            width: Theme.s(300)
            spacing: Theme.s(10)
            Row {
                spacing: Theme.s(12)
                ClippingRectangle {
                    width: Theme.s(56); height: Theme.s(56); radius: Theme.s(8)
                    color: Theme.layer3
                    Image { anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.s(232)
                    Label { text: root.player?.trackTitle ?? ""; color: Theme.textHi; font.pixelSize: Theme.s(14); font.weight: Font.Medium; width: parent.width }
                    Label { text: [root.player?.trackArtist, root.player?.identity].filter(Boolean).join(" · "); color: Theme.textDim; width: parent.width }
                }
            }
            // Progreso (se refresca cada segundo mientras está abierto); en vivo no hay duración
            LiveBadge { visible: Media.live }
            Rectangle {
                visible: !Media.live
                width: parent.width; height: Theme.s(4); radius: Theme.s(2)
                color: Theme.layer4
                Rectangle {
                    height: parent.height; radius: Theme.s(2)
                    color: Theme.primary
                    width: root.player && root.player.length > 0 ? parent.width * Math.min(1, root.player.position / root.player.length) : 0
                }
            }
            Timer { running: pop.open && (root.player?.isPlaying ?? false); interval: 1000; repeat: true; onTriggered: root.player.positionChanged() }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.s(6)
                BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); Icon { text: "skip_previous"; fill: true; size: Theme.s(20) } onClicked: root.player?.previous() }
                BarButton {
                    implicitWidth: Theme.s(44); implicitHeight: Theme.s(36); baseColor: Theme.primary
                    Icon { text: root.player?.isPlaying ? "pause" : "play_arrow"; fill: true; size: Theme.s(20); color: Theme.onPrimary }
                    onClicked: root.player?.togglePlaying()
                }
                BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); Icon { text: "skip_next"; fill: true; size: Theme.s(20) } onClicked: root.player?.next() }
            }
        }
    }
}
