pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Pipewire
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Output or input: its volume, the device and (for output) each app's volume.
Column {
    id: root
    property bool inPiece: false
    property bool input: false
    spacing: Theme.s(6)
    readonly property bool muted: input ? Audio.sourceMuted : Audio.sinkMuted
    readonly property var devices: Pipewire.nodes.values.filter(n => n.audio && !n.isStream
        && (input ? !n.isSink && !(n.name ?? "").endsWith(".monitor") : n.isSink))
    readonly property var current: input ? Pipewire.defaultAudioSource : Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.devices }

    function nameOf(n) { return n?.description || n?.nickname || n?.name || "—"; }
    function iconFor(n) {
        const s = ((n?.description ?? "") + " " + (n?.name ?? "")).toLowerCase();
        if (input) return s.includes("bluez") || s.includes("headset") ? "headset_mic" : "mic";
        return s.includes("bluez") || s.includes("headphone") || s.includes("headset") ? "headphones"
            : s.includes("hdmi") || s.includes("displayport") ? "tv" : s.includes("usb") ? "usb" : "speaker";
    }

    component VolumeRow: Item {
        id: line
        property string icon
        property bool muted: false
        property string name: ""
        property real value: 0          // what the slider shows, 0–1
        property string valueText
        signal muteClicked()
        signal moved(real value)
        width: root.width; height: Theme.s(32)
        BarButton {
            id: muteBtn
            anchors.verticalCenter: parent.verticalCenter
            onClicked: line.muteClicked()
            Icon { anchors.verticalCenter: parent.verticalCenter; text: line.icon; color: line.muted ? Theme.error : Theme.textDim }
        }
        Label {
            id: nameLabel
            visible: line.name !== ""
            anchors { left: muteBtn.right; leftMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
            width: visible ? Theme.s(88) : 0
            text: line.name
        }
        Slider {
            anchors { left: nameLabel.visible ? nameLabel.right : muteBtn.right; leftMargin: Theme.s(12); right: percent.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            value: line.value
            wheel: true
            onMoved: v => line.moved(v)
        }
        Label { id: percent; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Theme.s(38); horizontalAlignment: Text.AlignRight
            text: line.valueText; color: Theme.textDim; font.pixelSize: Theme.s(12) }
    }

    PanelHeader {
        panel: "volumeMixer"; title: "Sound"; inPiece: root.inPiece
        Segmented { options: [{ value: false, label: "Output" }, { value: true, label: "Input" }]; value: root.input; onPicked: v => root.input = v }
    }
    VolumeRow {
        icon: root.input ? (root.muted ? "mic_off" : "mic") : (root.muted ? "volume_off" : "volume_up")
        muted: root.muted
        value: root.input ? Audio.micVolume : Audio.volume / Audio.maxVolume
        valueText: Math.round((root.input ? Audio.micVolume : Audio.volume) * 100) + "%"
        onMuteClicked: root.input ? Audio.toggleMicMute() : Audio.toggleMute()
        onMoved: v => root.input ? Audio.setMicVolume(v) : Audio.setVolume(v * Audio.maxVolume)
    }

    Label { topPadding: Theme.s(4); text: "Device"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
    Column {
        width: parent.width
        Repeater {
            model: root.devices
            Rectangle {
                id: dev
                required property var modelData
                readonly property bool selected: modelData === root.current
                readonly property color tone: selected ? Theme.textOnPrimaryContainer : Theme.text
                width: root.width; height: Theme.s(34)
                radius: Theme.radiusControl
                color: selected ? Theme.primaryContainer : hov.hovered ? Theme.layer3 : "transparent"
                HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (root.input) Pipewire.preferredDefaultAudioSource = dev.modelData;
                        else Pipewire.preferredDefaultAudioSink = dev.modelData;
                    }
                }
                Icon { id: devIcon; x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; text: root.iconFor(dev.modelData); fill: dev.selected; color: dev.tone }
                Label {
                    anchors { left: devIcon.right; leftMargin: Theme.s(8); right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                    text: root.nameOf(dev.modelData); color: dev.tone
                }
            }
        }
    }
    Label { visible: root.devices.length === 0; text: "No device connected"; color: Theme.textDim }

    Label { visible: !root.input; topPadding: Theme.s(4); text: "Apps"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
    Label { visible: !root.input && Audio.streams.length === 0; text: "No app is playing sound" }
    Column {
        visible: !root.input
        width: parent.width
        Repeater {
            model: root.input ? [] : Audio.streams
            VolumeRow {
                required property var modelData
                icon: muted ? "volume_off" : "volume_up"
                muted: modelData.audio.muted
                name: Audio.streamName(modelData)
                value: modelData.audio.volume
                valueText: Math.round(modelData.audio.volume * 100) + "%"
                onMuteClicked: modelData.audio.muted = !modelData.audio.muted
                onMoved: v => modelData.audio.volume = v
            }
        }
    }
}
