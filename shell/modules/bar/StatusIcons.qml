import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services

// Estados: grabación, cámara en uso, mic y audio muteados (solo cuando aplica), red, bluetooth y batería.
BarButton {
    id: root
    active: GlobalState.sidebarOpen
    // Las píldoras no reciben clic ni hover (el MouseArea del botón está encima): se decide por posición
    function over(pill, x, y) {
        return pill.width > 0 && pill.parent.parent.shown && pill.contains(pill.mapFromItem(root, x, y));
    }
    function hovering(pill) { return root.hovered && over(pill, root.mouseX, root.mouseY); }
    onClicked: m => {
        if (over(recPill, m.x, m.y)) Recorder.stop();
        else if (over(songPill, m.x, m.y)) Toggles.toggleRecognize();
        else if (over(camPill, m.x, m.y)) GlobalState.openSettings("camera");
        else GlobalState.sidebarOpen = !GlobalState.sidebarOpen;
    }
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
            id: recPill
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
        }
    }
    // Identificando canción (songrec): visible hasta que termina; clic la detiene
    Conditional {
        shown: Toggles.recognizing
        Rectangle {
            id: songPill
            anchors.verticalCenter: parent.verticalCenter
            width: songRow.implicitWidth + 14; height: Theme.s(22); radius: Theme.radiusSmall
            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
            Row {
                id: songRow
                anchors.centerIn: parent
                spacing: Theme.s(5)
                Row {   // nivel real de lo que escucha (cava sobre la misma salida que songrec): en silencio quedan quietas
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
                            // raíz: que un sonido bajo (agudos) igual se note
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
            ToolTipLabel {
                shown: root.hovering(songPill)
                text: `Identifying the song playing · stops on its own in ${Toggles.recognizeLeft} s · click to stop`
            }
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
            ToolTipLabel {
                shown: root.hovering(camPill)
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

    // Batería (mockup 25): solo en equipos que tienen una; ícono horizontal que se vacía y el porcentaje
    readonly property var battery: UPower.displayDevice
    readonly property real batPct: battery?.percentage ?? 0
    readonly property int batPercent: Math.round(batPct * 100)
    readonly property int batState: battery?.state ?? UPowerDeviceState.Unknown
    readonly property bool charging: batState === UPowerDeviceState.Charging
    // Sin batería (PC de escritorio) UPower informa 0%: no es "crítica" (el ícono oculto parpadeaba sin parar y
    // redibujaba las barras)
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
            ToolTipLabel { shown: root.hovering(batPill); text: root.batTip }
        }
    }
}
