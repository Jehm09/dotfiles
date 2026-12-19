pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.Pipewire
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Mezclador: salida o entrada, su volumen, el dispositivo y (en salida) el volumen de cada app.
OverlayWidget {
    id: root
    widgetId: "volumeMixer"
    minWidth: Theme.s(300)
    minHeight: Theme.s(300)
    defaultWidth: Theme.s(340)
    defaultHeight: Theme.s(480)

    property bool input: false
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

    Segmented {
        id: tabs
        x: Theme.s(4); y: Theme.s(4)
        options: [{ value: false, label: "Output", icon: "media_output" }, { value: true, label: "Input", icon: "mic" }]
        value: root.input
        onPicked: v => root.input = v
    }

    Flickable {
        anchors { top: tabs.bottom; topMargin: Theme.s(10); left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.s(4) }
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column
            width: parent.width
            spacing: Theme.s(6)

            // Volumen del dispositivo por defecto
            Row {
                width: parent.width
                spacing: Theme.s(8)
                BarButton {
                    id: muteBtn
                    implicitWidth: Theme.s(32); implicitHeight: Theme.s(32); anchors.verticalCenter: parent.verticalCenter
                    readonly property bool muted: root.input ? Audio.sourceMuted : Audio.sinkMuted
                    onClicked: root.input ? Audio.toggleMicMute() : Audio.toggleMute()
                    Icon { text: root.input ? (muteBtn.muted ? "mic_off" : "mic") : (muteBtn.muted ? "volume_off" : "volume_up")
                        color: muteBtn.muted ? Theme.error : Theme.text; size: Theme.s(19) }
                }
                Slider {
                    width: parent.width - Theme.s(32) - pct.width - Theme.s(16)
                    anchors.verticalCenter: parent.verticalCenter
                    showBubble: false
                    value: root.input ? Audio.micVolume : Audio.volume / Audio.maxVolume
                    onMoved: v => root.input ? Audio.setMicVolume(v) : Audio.setVolume(v * Audio.maxVolume)
                }
                Label { id: pct; width: Theme.s(40); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter
                    text: Math.round((root.input ? Audio.micVolume : Audio.volume) * 100) + "%"; color: Theme.textDim }
            }

            Label { topPadding: Theme.s(6); text: "Device"; color: Theme.primary; font.weight: Font.Medium }
            Repeater {
                model: root.devices
                delegate: Rectangle {
                    id: dev
                    required property var modelData
                    readonly property bool selected: modelData === root.current
                    width: column.width; height: Theme.s(40)
                    radius: Theme.radiusControl
                    color: selected ? Theme.primaryContainer : hov.hovered ? Theme.layer3 : "transparent"
                    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            if (root.input) Pipewire.preferredDefaultAudioSource = dev.modelData;
                            else Pipewire.preferredDefaultAudioSink = dev.modelData;
                        }
                    }
                    Icon { id: devIcon; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
                        text: root.iconFor(dev.modelData); fill: dev.selected; color: dev.selected ? Theme.onPrimaryContainer : Theme.text }
                    Label {
                        anchors { left: devIcon.right; leftMargin: Theme.s(10); right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        text: root.nameOf(dev.modelData)
                        color: dev.selected ? Theme.onPrimaryContainer : Theme.text
                        font.weight: dev.selected ? Font.Medium : Font.Normal
                    }
                }
            }

            Label { visible: !root.input; topPadding: Theme.s(8); text: "Apps"; color: Theme.primary; font.weight: Font.Medium }
            Label {
                visible: !root.input && Audio.streams.length === 0
                width: parent.width; topPadding: Theme.s(6)
                text: "No app is playing sound"; color: Theme.textDim; font.pixelSize: Theme.s(12.5)
            }
            Repeater {
                model: root.input ? [] : Audio.streams
                delegate: Item {
                    id: stream
                    required property var modelData
                    width: column.width; height: Theme.s(54)
                    AppIcon { id: appIcon; size: Theme.s(26); anchors.verticalCenter: parent.verticalCenter
                        source: AppIcons.forApp(Audio.streamIcon(stream.modelData)); fallback: "music_note" }
                    Column {
                        anchors { left: appIcon.right; leftMargin: Theme.s(10); right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(2)
                        Label { width: parent.width; text: Audio.streamName(stream.modelData); font.pixelSize: Theme.s(12.5) }
                        Row {
                            width: parent.width
                            spacing: Theme.s(6)
                            BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); anchors.verticalCenter: parent.verticalCenter
                                onClicked: stream.modelData.audio.muted = !stream.modelData.audio.muted
                                Icon { text: stream.modelData.audio.muted ? "volume_off" : "volume_up"; size: Theme.s(16); color: stream.modelData.audio.muted ? Theme.error : Theme.textDim } }
                            Slider { width: parent.width - Theme.s(26) - streamPct.width - Theme.s(12); anchors.verticalCenter: parent.verticalCenter; showBubble: false
                                value: stream.modelData.audio.volume; onMoved: v => stream.modelData.audio.volume = v }
                            Label { id: streamPct; width: Theme.s(38); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(stream.modelData.audio.volume * 100) + "%"; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
                        }
                    }
                }
            }
        }
    }
}
