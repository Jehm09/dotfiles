import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Bluetooth
import qs.common
import qs.common.widgets
import qs.services

// Estados: grabación, cámara en uso, mic y audio muteados (solo cuando aplica), red y bluetooth.
BarButton {
    id: root
    active: GlobalState.sidebarOpen
    onClicked: GlobalState.sidebarOpen = !GlobalState.sidebarOpen
    padding: Theme.s(4)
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

    // Aparece/desaparece estirándose
    component Conditional: Item {
        id: cond
        property bool shown
        default property alias content: holder.data
        implicitHeight: Theme.s(24)
        implicitWidth: shown ? holder.implicitWidth + Theme.s(2) : 0
        opacity: shown ? 1 : 0
        clip: true
        anchors.verticalCenter: parent.verticalCenter
        Behavior on implicitWidth { Anim { duration: 300 } }
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Row { id: holder; anchors.verticalCenter: parent.verticalCenter; height: Theme.s(24) }
    }

    Conditional {
        shown: Recorder.recording
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: recRow.implicitWidth + 14; height: Theme.s(22); radius: Theme.radiusSmall
            color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14)
            Row {
                id: recRow
                anchors.centerIn: parent
                spacing: Theme.s(5)
                Rectangle {
                    width: Theme.s(7); height: Theme.s(7); radius: Theme.s(4); color: Theme.error
                    anchors.verticalCenter: parent.verticalCenter
                    SequentialAnimation on opacity { running: Recorder.recording; loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: 700 } NumberAnimation { to: 1; duration: 700 } }
                }
                Label {
                    text: `${String(Math.floor(Recorder.seconds / 60)).padStart(2, "0")}:${String(Recorder.seconds % 60).padStart(2, "0")}`
                    color: Theme.error; font.pixelSize: Theme.s(12); font.weight: Font.Medium
                }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Recorder.stop() }
        }
    }
    // Cámara en uso (como el punto verde de Android): la app que la tiene; en rojo si es un proceso del sistema
    readonly property var camUser: Webcam.users.find(u => u.system) ?? Webcam.users.find(u => !u.shell) ?? Webcam.users[0] ?? null
    Conditional {
        shown: !!root.camUser && Config.options.camera.showInBar
        Rectangle {
            id: camPill
            readonly property color tone: root.camUser?.system ? Theme.error : Theme.ok
            anchors.verticalCenter: parent.verticalCenter
            width: camRow.implicitWidth + 14; height: Theme.s(22); radius: Theme.radiusSmall
            color: Qt.rgba(tone.r, tone.g, tone.b, 0.16)
            Row {
                id: camRow
                anchors.centerIn: parent
                spacing: Theme.s(4)
                Icon { text: "videocam"; size: Theme.s(15); color: camPill.tone; anchors.verticalCenter: parent.verticalCenter }
                Label {
                    text: !root.camUser ? "" : (root.camUser.system ? "Unknown" : root.camUser.app) + (Webcam.users.length > 1 ? ` +${Webcam.users.length - 1}` : "")
                    color: camPill.tone; font.pixelSize: Theme.s(12); font.weight: Font.Medium
                    elide: Text.ElideRight; width: Math.min(implicitWidth, Theme.s(120))
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            MouseArea { id: camArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: GlobalState.openSettings("camera") }
            ToolTipLabel {
                shown: camArea.containsMouse
                text: Webcam.users.map(u => `Camera in use by ${u.app} since ${Qt.formatTime(new Date(u.start), "hh:mm")}`).join("\n") + " · click: Settings → Camera"
            }
        }
    }
    readonly property bool always: !Config.options.bar.statusOnlyWhenMuted
    Conditional { shown: root.sourceMuted || root.always
        Icon { text: root.sourceMuted ? "mic_off" : "mic"; color: root.sourceMuted ? Theme.error : Theme.text; size: Theme.s(16); width: Theme.s(22); height: Theme.s(24) } }
    Conditional { shown: root.sinkMuted || root.always
        Icon { text: root.sinkMuted ? "volume_off" : "volume_up"; color: root.sinkMuted ? Theme.error : Theme.text; size: Theme.s(16); width: Theme.s(22); height: Theme.s(24) } }
    Icon { text: root.netIcon; size: Theme.s(16); width: Theme.s(22); anchors.verticalCenter: parent.verticalCenter }
    Icon { text: root.btIcon; size: Theme.s(16); width: Theme.s(22); anchors.verticalCenter: parent.verticalCenter }
}
