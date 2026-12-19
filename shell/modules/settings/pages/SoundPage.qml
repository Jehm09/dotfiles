pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Sonido: dispositivo y volumen de salida y de entrada, ecualizador y el volumen de cada app.
Page {
    id: page
    title: "Sound"
    description: "Output and input devices, equalizer and per-app volume."
    readonly property var cfg: Config.options.sound

    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var sources: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream && !(n.name ?? "").endsWith(".monitor"))
    PwObjectTracker { objects: [...page.sinks, ...page.sources, ...Audio.streams] }

    function nameOf(n) { return n?.description || n?.nickname || n?.name || "—"; }
    function deviceIcon(n) {
        const s = ((n?.description ?? "") + " " + (n?.name ?? "")).toLowerCase();
        return s.includes("bluez") || s.includes("headphone") || s.includes("headset") ? "headphones"
            : s.includes("hdmi") || s.includes("displayport") ? "tv"
            : s.includes("usb") ? "usb" : "speaker";
    }

    Section {
        icon: "speaker"; title: "Output"
        SettingRow {
            divider: false
            label: "Device"; description: "Where system audio plays"
            Dropdown {
                minWidth: Theme.s(280)
                options: page.sinks.map(n => ({ value: n, label: page.nameOf(n), icon: page.deviceIcon(n) }))
                value: Pipewire.defaultAudioSink
                onPicked: v => Pipewire.preferredDefaultAudioSink = v
            }
        }
        SettingRow {
            label: "Volume"
            Row {
                spacing: Theme.s(6)
                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); anchors.verticalCenter: parent.verticalCenter
                    Icon { text: Audio.sinkMuted ? "volume_off" : "volume_up"; color: Audio.sinkMuted ? Theme.error : Theme.textDim }
                    onClicked: Audio.toggleMute() }
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; value: Audio.volume; to: Audio.maxVolume; suffix: "%"; displayFactor: 100; onMoved: v => Audio.setVolume(v) }
            }
        }
        SettingRow {
            label: "Per-device volume"; description: "Each output remembers its level and gets it back when it's the default again"
            Switch { checked: page.cfg.perDeviceVolume; onToggled: page.cfg.perDeviceVolume = !page.cfg.perDeviceVolume }
        }
        SettingRow {
            label: "Over-amplification"; description: "Allow volume above 100%, up to 150% (may distort)"
            Switch { checked: page.cfg.overAmplify; onToggled: page.cfg.overAmplify = !page.cfg.overAmplify }
        }
    }

    Section {
        icon: "equalizer"; title: "Equalizer"
        actions: [
            BarButton {
                implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Icon { text: "open_in_new"; size: Theme.s(15); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                Label { text: "EasyEffects"; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                onClicked: Quickshell.execDetached(["easyeffects"])
            }
        ]
        SettingRow {
            divider: false
            label: "Built-in equalizer"; description: "Presets and 10 bands here. Meanwhile EasyEffects (already running) does it."; pending: true
            Segmented { options: ["Flat", "Bass", "Vocal", "Custom"]; value: "Flat" }
        }
    }

    // Mezclador e Input lado a lado
    Row {
        width: parent.width
        spacing: Theme.s(16)

        Section {
            width: (parent.width - parent.spacing) / 2
            icon: "tune"; title: "Volume mixer"
            Label {
                visible: Audio.streams.length === 0
                width: parent.width; topPadding: Theme.s(16); bottomPadding: Theme.s(16)
                text: "No app is playing sound"; color: Theme.textDim; font.pixelSize: Theme.s(12.5)
            }
            Repeater {
                model: Audio.streams
                delegate: Item {
                    id: stream
                    required property var modelData
                    required property int index
                    width: parent.width; height: Theme.s(60)
                    Rectangle { visible: stream.index > 0; width: parent.width; height: 1; color: Theme.line }
                    AppIcon { id: sIcon; size: Theme.s(26); anchors.verticalCenter: parent.verticalCenter
                        source: AppIcons.forApp(Audio.streamIcon(stream.modelData)); fallback: "music_note" }
                    Column {
                        anchors { left: sIcon.right; leftMargin: Theme.s(12); right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(4)
                        Label { width: parent.width; text: Audio.streamName(stream.modelData); font.pixelSize: Theme.s(12.5); color: Theme.text }
                        Row {
                            width: parent.width
                            spacing: Theme.s(6)
                            BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); anchors.verticalCenter: parent.verticalCenter
                                Icon { text: stream.modelData.audio.muted ? "volume_off" : "volume_up"; size: Theme.s(16); color: stream.modelData.audio.muted ? Theme.error : Theme.textDim }
                                onClicked: stream.modelData.audio.muted = !stream.modelData.audio.muted }
                            Slider { width: parent.width - Theme.s(32) - pct.width - Theme.s(12); anchors.verticalCenter: parent.verticalCenter; showBubble: false
                                value: stream.modelData.audio.volume; onMoved: v => stream.modelData.audio.volume = v }
                            Label { id: pct; width: Theme.s(38); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter
                                text: Math.round(stream.modelData.audio.volume * 100) + "%"; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
                        }
                    }
                }
            }
        }

        Section {
            width: (parent.width - parent.spacing) / 2
            icon: "mic"; title: "Input"
            Item {
                width: parent.width; height: Theme.s(52)
                Dropdown {
                    width: parent.width; anchors.verticalCenter: parent.verticalCenter
                    options: page.sources.map(n => ({ value: n, label: page.nameOf(n), icon: "mic_external_on" }))
                    value: Pipewire.defaultAudioSource
                    onPicked: v => Pipewire.preferredDefaultAudioSource = v
                }
            }
            Item {
                width: parent.width; height: Theme.s(48)
                Rectangle { width: parent.width; height: 1; color: Theme.line }
                BarButton { id: micMute; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); anchors.verticalCenter: parent.verticalCenter
                    Icon { text: Audio.sourceMuted ? "mic_off" : "mic"; color: Audio.sourceMuted ? Theme.error : Theme.textDim }
                    onClicked: Audio.toggleMicMute() }
                Slider { anchors { left: micMute.right; leftMargin: Theme.s(8); right: micPct.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                    showBubble: false; value: Audio.micVolume; onMoved: v => Audio.setMicVolume(v) }
                Label { id: micPct; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Theme.s(38); horizontalAlignment: Text.AlignRight
                    text: Math.round(Audio.micVolume * 100) + "%"; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
            }
            SettingRow { label: "Level meter"; description: "Live input level"; pending: true
                Icon { text: "graphic_eq"; size: Theme.s(18); color: Theme.textDim } }
            SettingRow { label: "Noise suppression"; description: "RNNoise filter"; pending: true
                Switch { checked: false } }
        }
    }
}
