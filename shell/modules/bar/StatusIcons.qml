import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services

// States: music, recording, camera in use, muted mic and audio (only when relevant), network, bluetooth and battery.
// Each one is its own button and opens only its own panel.
Row {
    id: root
    spacing: Theme.s(2)

    PwObjectTracker { objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource] }
    readonly property bool sinkMuted: Pipewire.defaultAudioSink?.audio?.muted ?? false
    readonly property bool sourceMuted: Pipewire.defaultAudioSource?.audio?.muted ?? false

    readonly property var devices: Networking.devices.values
    readonly property var wired: devices.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: wifi ? (wifi.networks.values.find(n => n.connected) ?? null) : null
    readonly property string netIcon: {
        if (wired) return "lan";
        if (!Networking.wifiEnabled) return "wifi_off";
        if (!wifiNet) return "signal_wifi_statusbar_not_connected";
        const s = wifiNet.signalStrength;
        return s > 0.75 ? "wifi" : s > 0.5 ? "network_wifi_3_bar" : s > 0.25 ? "network_wifi_2_bar" : "network_wifi_1_bar";
    }

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btConnected: Bluetooth.devices.values.some(d => d.connected)
    readonly property string btIcon: !adapter || !adapter.enabled ? "bluetooth_disabled" : btConnected ? "bluetooth_connected" : "bluetooth"

    // Appears/disappears by stretching
    component Conditional: Item {
        id: cond
        property bool shown
        default property alias content: holder.data
        implicitHeight: Theme.s(28)
        implicitWidth: shown ? holder.implicitWidth : 0
        visible: implicitWidth > 0
        opacity: shown ? 1 : 0
        clip: true
        anchors.verticalCenter: parent.verticalCenter
        Behavior on implicitWidth { Anim { duration: Theme.ms(300) } }
        Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
        Row { id: holder; anchors.verticalCenter: parent.verticalCenter; height: Theme.s(28) }
    }

    Conditional {
        shown: mediaPill.show
        MediaChip {
            id: mediaPill
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    Conditional {
        shown: Recorder.recording
        StatePill {
            tone: Theme.error
            tooltip: "Stop recording"
            onClicked: Recorder.stop()
            Rectangle {
                width: Theme.s(7); height: Theme.s(7); radius: Theme.s(4); color: Theme.error
                anchors.verticalCenter: parent.verticalCenter
                SequentialAnimation on opacity { running: Recorder.recording; loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
            }
            Label {
                text: `${String(Math.floor(Recorder.seconds / 60)).padStart(2, "0")}:${String(Recorder.seconds % 60).padStart(2, "0")}`
                color: Theme.error; font.pixelSize: Theme.s(12); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    // Identifying a song (songrec): visible until it ends; click stops it
    Conditional {
        shown: Toggles.recognizing
        StatePill {
            tone: Theme.primary
            tooltip: `Identifying the song playing · stops on its own in ${Toggles.recognizeLeft} s · click to stop`
            onClicked: Toggles.toggleRecognize()
            Row {   // real level of what it hears (cava on the same output as songrec): still in silence
                id: eq
                readonly property var levels: Cava.grouped(3)
                readonly property bool listening: Toggles.recognizing
                onListeningChanged: Cava.hold("songPill", listening, true)
                Component.onCompleted: Cava.hold("songPill", listening, true)
                Component.onDestruction: Cava.hold("songPill", false)
                anchors.verticalCenter: parent.verticalCenter
                height: Theme.s(12); spacing: Theme.s(2)
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: Theme.s(3); radius: width / 2; color: Theme.primary
                        // root: so a quiet sound (treble) still shows
                        height: Theme.s(3) + Theme.s(9) * Math.sqrt(eq.levels[index] ?? 0)
                    }
                }
            }
            Label { text: "Song"; color: Theme.primary; font.pixelSize: Theme.s(12); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            Label {
                text: `${Toggles.recognizeLeft}s`; color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.75)
                font.pixelSize: Theme.s(12)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    // Camera in use (like Android's green dot): the app that has it; red if it's a system process
    readonly property var camUser: Webcam.users.find(u => u.system) ?? Webcam.users.find(u => !u.shell) ?? Webcam.users[0] ?? null
    Conditional {
        shown: !!root.camUser && Config.options.camera.showInBar
        StatePill {
            id: camPill
            tone: root.camUser?.system ? Theme.error : Theme.ok
            spacing: Theme.s(4)
            tooltip: Webcam.users.map(u => `Camera in use by ${u.app} since ${Qt.formatTime(new Date(u.start), "hh:mm")}`).join("\n") + " · click: Settings → Camera"
            onClicked: GlobalState.openSettings("camera")
            Icon { text: "videocam"; size: Theme.s(15); color: camPill.tone; anchors.verticalCenter: parent.verticalCenter }
            Label {
                text: !root.camUser ? "" : (root.camUser.system ? "Unknown" : root.camUser.app) + (Webcam.users.length > 1 ? ` +${Webcam.users.length - 1}` : "")
                color: camPill.tone; font.pixelSize: Theme.s(12); font.weight: Font.Medium
                elide: Text.ElideRight; width: Math.min(implicitWidth, Theme.s(120))
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    readonly property bool always: !Config.options.bar.statusOnlyWhenMuted
    Conditional { shown: root.sourceMuted || root.always
        StateIcon { panel: "input"; icon: root.sourceMuted ? "mic_off" : "mic"; tooltip: root.sourceMuted ? "Microphone · muted" : "Microphone"; tint: root.sourceMuted ? Theme.error : Theme.text } }
    Conditional { shown: root.sinkMuted || root.always
        StateIcon { panel: "output"; icon: root.sinkMuted ? "volume_off" : "volume_up"; tooltip: root.sinkMuted ? "Sound · muted" : `Sound · ${Math.round(Audio.volume * 100)}%`; tint: root.sinkMuted ? Theme.error : Theme.text } }
    StateIcon { panel: "wifi"; icon: root.netIcon; tooltip: `Network · ${root.wired ? "Ethernet" : root.wifiNet?.name ?? "not connected"}` }
    StateIcon { panel: "bluetooth"; icon: root.btIcon; tooltip: `Bluetooth · ${!root.adapter?.enabled ? "off" : Bluetooth.devices.values.find(d => d.connected)?.name ?? "on"}` }

    // Battery: only on machines that have one; horizontal icon that empties and the percentage
    readonly property var battery: UPower.displayDevice
    readonly property real batPct: battery?.percentage ?? 0
    readonly property int batPercent: Math.round(batPct * 100)
    readonly property int batState: battery?.state ?? UPowerDeviceState.Unknown
    readonly property bool charging: batState === UPowerDeviceState.Charging
    // Without a battery (desktop PC) UPower reports 0%: it's not "critical" (the hidden icon blinked nonstop and
    // redrew the bars)
    readonly property bool hasBattery: battery?.isLaptopBattery ?? false
    readonly property bool batCritical: hasBattery && !charging && batPct <= 0.10
    readonly property color batTone: charging ? Theme.ok : batCritical ? Theme.error : batPct <= 0.20 ? Theme.warn : Theme.text
    readonly property string batIcon: charging ? "battery_android_bolt" : batCritical ? "battery_android_alert"
        : batPct >= 0.95 ? "battery_android_full" : batPct <= 0.20 ? "battery_android_1" : "battery_android_" + Math.min(6, Math.max(2, Math.ceil(batPct * 6)))
    function duration(sec) { const h = Math.floor(sec / 3600), m = Math.round(sec % 3600 / 60); return h ? `${h} h ${m} min` : `${m} min`; }
    readonly property string batTip: {
        if (batState === UPowerDeviceState.FullyCharged || (!UPower.onBattery && !charging && batPct >= 0.95)) return "Plugged in · fully charged";
        if (batState === UPowerDeviceState.PendingCharge || (!UPower.onBattery && !charging)) return `${batPercent}% · plugged in, not charging`;
        if (charging) return (battery?.timeToFull ?? 0) > 0 ? `Charging · full in ${duration(battery.timeToFull)}` : `Charging · ${batPercent}%`;
        return `${batPercent}%` + ((battery?.timeToEmpty ?? 0) > 0 ? ` · ${duration(battery.timeToEmpty)} left` : "") + (batCritical ? " · plug in the charger" : "");
    }
    Conditional {
        shown: root.hasBattery
        Row {
            id: batPill
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Theme.s(2); rightPadding: Theme.s(2)
            spacing: Theme.s(3)
            Icon {
                id: batIconItem
                text: root.batIcon; fill: true; size: Theme.s(17); color: root.batTone
                anchors.verticalCenter: parent.verticalCenter
                SequentialAnimation on opacity { running: root.batCritical; loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 700 } NumberAnimation { to: 1; duration: 700 }
                    onStopped: batIconItem.opacity = 1 }
            }
            Label { text: `${root.batPercent}%`; color: root.batTone; font.pixelSize: Theme.s(12); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            HoverHandler { id: batHover }
            ToolTipLabel { shown: batHover.hovered; text: root.batTip }
        }
    }
    // The bell opens the controls; without it on the bar, this one does
    StateIcon { visible: Config.options.bar.hidden.includes("notifications"); panel: "controls"; icon: "tune"; tooltip: "Controls" }
}
