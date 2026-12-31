import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Main island: you, the quick buttons and the volume. Unfolded it also has every button with its state, and the mic.
Column {
    id: root
    signal openPage(string page)
    readonly property bool expanded: Config.options.sidebar.tilesExpanded
    function setExpanded(v) { Config.options.sidebar.tilesExpanded = v; }
    readonly property string userName: { const u = Quickshell.env("USER") || "?"; return u[0].toUpperCase() + u.slice(1); }
    spacing: Theme.s(12)

    component HeaderButton: BarButton {
        property string icon
        implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
        Icon { text: parent.parent.icon; color: Theme.textDim }
    }

    Item {
        width: parent.width; height: Theme.s(34)
        Avatar {
            id: avatar
            width: Theme.s(32); height: width
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: Theme.primaryContainer
                Label { anchors.centerIn: parent; text: root.userName[0]; color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold }
            }
        }
        Label { id: nameLabel; anchors { left: avatar.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            text: root.userName; color: Theme.textHi; font.weight: Font.Medium; width: Math.min(implicitWidth, Theme.s(110)) }
        Label { anchors { left: nameLabel.right; leftMargin: Theme.s(8); right: buttons.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            text: Uptime.text; color: Theme.textDim; font.pixelSize: Theme.s(12) }
        Row {
            id: buttons
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: Theme.s(2)
            HeaderButton { visible: root.expanded; icon: "edit"; tooltip: "Edit buttons"; onClicked: { GlobalState.sidebarOpen = false; GlobalState.openSettings("quick"); } }
            HeaderButton { visible: root.expanded; icon: "restart_alt"; tooltip: "Restart the shell"; onClicked: Quickshell.reload(true) }
            HeaderButton { visible: root.expanded; icon: "expand_less"; tooltip: "Show less"; onClicked: root.setExpanded(false) }
            HeaderButton { icon: "settings"; tooltip: "Settings"; onClicked: { GlobalState.sidebarOpen = false; GlobalState.openSettings(""); } }
            HeaderButton { icon: "power_settings_new"; tooltip: "Power"; onClicked: { GlobalState.sidebarOpen = false; GlobalState.sessionOpen = true; } }
        }
    }

    QuickTiles {
        width: parent.width
        compact: !root.expanded
        onOpenPage: p => root.openPage(p)
        onExpandRequested: root.setExpanded(true)
    }

    LevelSlider {
        width: parent.width
        icon: Audio.sinkMuted ? "volume_off" : "volume_up"
        label: "Volume"; muted: Audio.sinkMuted; value: Audio.volume
        onMoved: v => Audio.setVolume(v)
        onMuteToggled: Audio.toggleMute()
        onMenuRequested: root.openPage("output")
    }
    LevelSlider {
        visible: root.expanded
        width: parent.width
        icon: Audio.sourceMuted ? "mic_off" : "mic"
        label: "Microphone"; muted: Audio.sourceMuted; value: Audio.micVolume
        onMoved: v => Audio.setMicVolume(v)
        onMuteToggled: Audio.toggleMicMute()
        onMenuRequested: root.openPage("input")
    }
}
