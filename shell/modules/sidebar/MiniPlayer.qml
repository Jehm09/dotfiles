import QtQuick
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services

// What's playing, small: cover, title, progress and buttons. A click on the cover or the title opens the full player.
Item {
    id: root
    property bool active: true
    signal expandRequested()
    readonly property var player: Media.player
    readonly property real length: Media.trackLength(player)
    Timer { running: root.active && (root.player?.isPlaying ?? false); interval: 1000; repeat: true; onTriggered: root.player.positionChanged() }

    Column {
        visible: !root.player
        anchors.centerIn: parent
        spacing: Theme.s(6)
        Icon { anchors.horizontalCenter: parent.horizontalCenter; text: "music_off"; size: Theme.s(24); color: Theme.textDim }
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Not playing"; color: Theme.textDim }
    }
    Item {
        visible: !!root.player
        anchors.fill: parent
        Item {
            id: head
            width: parent.width; height: Theme.s(46)
            ClippingRectangle {
                id: cover
                width: Theme.s(46); height: width; radius: Theme.radiusControl
                color: Theme.layer3
                Icon { anchors.centerIn: parent; text: "music_note"; color: Theme.textDim }
                Image { anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 128 }
            }
            Column {
                anchors { left: cover.right; leftMargin: Theme.s(10); right: parent.right; verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: root.player?.trackTitle ?? ""; color: Theme.textHi; font.weight: Font.Medium }
                Label { width: parent.width; text: root.player?.trackArtist || root.player?.identity || ""; color: Theme.textDim; font.pixelSize: Theme.s(12) }
            }
            MouseArea { id: headArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.expandRequested() }
            ToolTipLabel { text: "Open the player"; shown: headArea.containsMouse }
        }
        Rectangle {
            anchors { bottom: buttons.top; bottomMargin: Theme.s(10) }
            visible: root.length > 0
            width: parent.width; height: Theme.s(4); radius: height / 2
            color: Theme.layer4
            Rectangle { width: parent.width * Math.max(0, Math.min(1, (root.player?.position ?? 0) / root.length)); height: parent.height; radius: parent.radius; color: Theme.primary }
        }
        Row {
            id: buttons
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            spacing: Theme.s(4)
            BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); radius: height / 2; tooltip: "Previous"; onClicked: root.player?.previous()
                Icon { text: "skip_previous"; fill: true; size: Theme.s(22) } }
            BarButton { implicitWidth: Theme.s(48); implicitHeight: Theme.s(36); radius: height / 2; baseColor: Theme.primary; onClicked: root.player?.togglePlaying()
                Icon { text: root.player?.isPlaying ? "pause" : "play_arrow"; fill: true; size: Theme.s(22); color: Theme.textOnPrimary } }
            BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); radius: height / 2; tooltip: "Next"; onClicked: root.player?.next()
                Icon { text: "skip_next"; fill: true; size: Theme.s(22) } }
        }
    }
}
