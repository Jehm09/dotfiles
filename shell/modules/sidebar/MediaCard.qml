import QtQuick
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.common
import qs.services
import qs.common.widgets

// Tarjeta de música; se pliega cuando no hay nada sonando.
Rectangle {
    id: root
    readonly property var player: Media.player
    readonly property bool show: !!player

    implicitHeight: show ? Theme.s(76) : 0
    opacity: show ? 1 : 0
    visible: implicitHeight > 0
    clip: true
    radius: Theme.radiusCard
    color: Theme.layer2
    border.width: 1
    border.color: Theme.line
    Behavior on implicitHeight { Anim { duration: 400 } }
    Behavior on opacity { NumberAnimation { duration: 250 } }

    ClippingRectangle {
        id: art
        x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
        width: Theme.s(54); height: width; radius: Theme.s(8)
        color: Theme.layer3
        Image { anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
    }
    Column {
        anchors { left: art.right; leftMargin: Theme.s(10); right: controls.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(2)
        Label { width: parent.width; text: root.player?.trackTitle ?? ""; color: Theme.textHi; font.weight: Font.Medium }
        Label { width: parent.width; text: [root.player?.trackArtist, root.player?.identity].filter(Boolean).join(" · "); color: Theme.textDim; font.pixelSize: Theme.s(12) }
        LiveBadge { visible: Media.live; small: true }
        Rectangle {
            visible: !Media.live
            width: parent.width; height: Theme.s(4); radius: height / 2
            color: Theme.layer4
            Rectangle {
                height: parent.height; radius: parent.radius; color: Theme.primary
                width: root.player && root.player.length > 0 ? parent.width * Math.min(1, root.player.position / root.player.length) : 0
            }
        }
    }
    Timer { running: root.visible && (root.player?.isPlaying ?? false); interval: 1000; repeat: true; onTriggered: root.player.positionChanged() }
    Row {
        id: controls
        anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(2)
        BarButton { implicitWidth: Theme.s(32); implicitHeight: Theme.s(32); Icon { text: "skip_previous"; fill: true; size: Theme.s(20) } onClicked: root.player?.previous() }
        BarButton {
            implicitWidth: Theme.s(38); implicitHeight: Theme.s(32); baseColor: Theme.primary
            Icon { text: root.player?.isPlaying ? "pause" : "play_arrow"; fill: true; size: Theme.s(20); color: Theme.onPrimary }
            onClicked: root.player?.togglePlaying()
        }
        BarButton { implicitWidth: Theme.s(32); implicitHeight: Theme.s(32); Icon { text: "skip_next"; fill: true; size: Theme.s(20) } onClicked: root.player?.next() }
    }
}
