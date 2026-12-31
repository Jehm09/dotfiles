pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.common
import qs.common.widgets
import qs.services

// Audio output or input (right click or arrow on the volume/mic button): volume and
// default device. The switch on top mutes.
DetailPage {
    id: root
    settingsPage: "sound"
    property bool input: false
    property bool mixer: false           // per-app volume below the devices
    title: input ? "Input" : "Output"
    enabledState: input ? !Audio.sourceMuted : !Audio.sinkMuted
    onToggleEnabled: input ? Audio.toggleMicMute() : Audio.toggleMute()

    readonly property var devices: Pipewire.nodes.values.filter(n => n.audio && !n.isStream
        && (input ? !n.isSink && !(n.name ?? "").endsWith(".monitor") : n.isSink))
    readonly property var current: input ? Pipewire.defaultAudioSource : Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.devices }

    function iconFor(n) {
        const s = ((n.description ?? "") + " " + (n.name ?? "")).toLowerCase();
        if (input) return s.includes("bluez") || s.includes("headset") ? "headset_mic" : "mic";
        return s.includes("bluez") || s.includes("headphone") || s.includes("headset") ? "headphones"
            : s.includes("hdmi") || s.includes("displayport") ? "tv" : s.includes("usb") ? "usb" : "speaker";
    }

    Column {
        anchors.fill: parent
        spacing: Theme.s(10)

        Row {
            width: parent.width
            spacing: Theme.s(10)
            Icon { id: volIcon; anchors.verticalCenter: parent.verticalCenter; size: Theme.s(20); color: Theme.textDim
                text: root.input ? (Audio.sourceMuted ? "mic_off" : "mic") : (Audio.sinkMuted ? "volume_off" : "volume_up") }
            Slider {
                width: parent.width - volIcon.width - pct.width - Theme.s(20)
                anchors.verticalCenter: parent.verticalCenter
                value: root.input ? Audio.micVolume : Audio.volume
                wheel: true; wheelMax: root.input ? 1 : Audio.maxVolume
                onMoved: v => root.input ? Audio.setMicVolume(v) : Audio.setVolume(v)
            }
            Label { id: pct; width: Theme.s(36); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter
                text: Math.round((root.input ? Audio.micVolume : Audio.volume) * 100); color: Theme.textDim }
        }

        ListView {
            id: list
            width: parent.width
            height: root.mixer ? Math.min(contentHeight, parent.height / 2) : parent.height - y
            clip: true
            spacing: Theme.s(2)
            model: root.devices
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool selected: modelData === root.current
                width: list.width; height: Theme.s(44)
                radius: Theme.radiusControl
                color: selected ? Theme.primaryContainer : hov.hovered ? Theme.layer3 : "transparent"
                HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (root.input) Pipewire.preferredDefaultAudioSource = row.modelData;
                        else Pipewire.preferredDefaultAudioSink = row.modelData;
                    }
                }
                Icon {
                    id: ic
                    x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
                    text: root.iconFor(row.modelData); fill: row.selected
                    color: row.selected ? Theme.textOnPrimaryContainer : Theme.text
                }
                Label {
                    anchors { left: ic.right; leftMargin: Theme.s(10); right: check.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                    text: row.modelData.description || row.modelData.nickname || row.modelData.name
                    color: row.selected ? Theme.textOnPrimaryContainer : Theme.text
                    font.weight: row.selected ? Font.Medium : Font.Normal
                }
                Icon {
                    id: check
                    anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    visible: row.selected; text: "check"; color: Theme.textOnPrimaryContainer; size: Theme.s(18)
                }
            }
        }
        Label { visible: root.mixer; text: "Apps"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
        VolumeMixer { visible: root.mixer; width: parent.width; height: parent.height - y }
    }
}
