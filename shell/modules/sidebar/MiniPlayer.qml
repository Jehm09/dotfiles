import QtQuick
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.media

// What's playing, small: the cover fills the card and darkens toward the bottom, where the title and the buttons are.
// A click on the cover or the title opens the full player.
Item {
    id: root
    property bool active: true
    property real radius: Theme.radiusCard
    signal expandRequested()
    readonly property var player: Media.player
    readonly property real length: Media.trackLength(player)
    readonly property bool live: Media.isLive(player)
    readonly property int pad: Theme.s(12)
    // Some apps keep counting after the end: never more than the length
    function pos(): real { const p = player?.position ?? 0; return length > 0 ? Math.min(p, length) : p; }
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
        ClippingRectangle {
            anchors { fill: parent; margins: 1 }       // inside the border of the card
            radius: root.radius - 1
            color: Theme.layer2
            Icon { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.s(20) }
                visible: cover.status !== Image.Ready; text: "music_note"; size: Theme.s(28); color: Theme.textDim }
            Image { id: cover; anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 400 }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.1) }
                    GradientStop { position: 0.45; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.72) }
                    GradientStop { position: 1; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.96) }
                }
            }
        }
        MouseArea { id: openArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.expandRequested() }
        ToolTipLabel { text: [root.player?.trackTitle, root.player?.trackArtist].filter(Boolean).join(" · "); shown: openArea.containsMouse && Theme.reduceMotion }       // otherwise the name slides

        Column {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.pad; bottomMargin: Theme.s(8) }
            MarqueeLabel { width: parent.width; active: root.active; hovered: openArea.containsMouse; text: root.player?.trackTitle ?? ""; color: Theme.textHi; font.pixelSize: Theme.s(14); font.weight: Font.DemiBold }
            MarqueeLabel { width: parent.width; active: root.active; hovered: openArea.containsMouse; text: root.player?.trackArtist || root.player?.identity || ""; color: Theme.text; font.pixelSize: Theme.s(12) }
            Item { width: 1; height: Theme.s(6) }
            Item {
                width: parent.width; height: Theme.s(36)
                BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); radius: height / 2; tooltip: "Previous"
                    enabled: root.player?.canGoPrevious ?? true; opacity: enabled ? 1 : 0.4; onClicked: root.player?.previous()
                    Icon { text: "skip_previous"; fill: true; size: Theme.s(22); color: Theme.textHi } }
                BarButton { anchors.horizontalCenter: parent.horizontalCenter; implicitWidth: Theme.s(48); implicitHeight: Theme.s(36); radius: height / 2
                    baseColor: Theme.primary; onClicked: root.player?.togglePlaying()
                    Icon { text: root.player?.isPlaying ? "pause" : "play_arrow"; fill: true; size: Theme.s(22); color: Theme.textOnPrimary } }
                BarButton { anchors.right: parent.right; implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); radius: height / 2; tooltip: "Next"
                    enabled: root.player?.canGoNext ?? true; opacity: enabled ? 1 : 0.4; onClicked: root.player?.next()
                    Icon { text: "skip_next"; fill: true; size: Theme.s(22); color: Theme.textHi } }
            }
            Item { width: 1; height: Theme.s(4) }
            LiveBadge { visible: root.live; small: true }
            SeekBar { visible: !root.live && root.length > 0; card: root; width: parent.width; thin: true; tone: Theme.primary }
        }
    }
}
