pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services

// Bar at the bottom: usage, capture, sound, FPS limit, notes and what stays on screen, with the time. Each group opens
// its panel above its button.
Item {
    id: root
    property bool open: false
    property real maxPanelHeight: Theme.s(700)
    readonly property var battery: UPower.displayDevice
    readonly property var panels: ["resources", "recorder", "volumeMixer", "fpsLimiter", "notes", "screen"]
    implicitWidth: bar.width
    implicitHeight: bar.height
    opacity: open ? 1 : 0
    visible: opacity > 0
    transform: Translate { y: root.open || Theme.reduceMotion ? 0 : Theme.s(24); Behavior on y { Anim {} } }
    Behavior on opacity { NumberAnimation { duration: Theme.durFast } }
    Component.onCompleted: Resources.tempWatchers++
    Component.onDestruction: Resources.tempWatchers--

    function step(by) {
        const n = panels.length, i = panels.indexOf(OverlayState.panel);
        OverlayState.panel = panels[i < 0 ? (by > 0 ? 0 : n - 1) : (i + by + n) % n];
    }

    component PanelButton: BarButton {
        id: button
        property string panel
        property string icon
        property string title: OverlayState.info(panel).title
        implicitWidth: Theme.s(38); implicitHeight: Theme.s(38)
        active: OverlayState.panel === panel
        tooltip: active ? "" : title
        onClicked: OverlayState.togglePanel(panel)
        Icon { anchors.verticalCenter: parent.verticalCenter; text: button.icon; size: Theme.s(20); fill: button.active; color: button.active ? Theme.primary : Theme.text }
    }
    component ActionIcon: BarButton {
        id: action
        property string icon
        property color tone: Theme.text
        property bool filled: false
        implicitWidth: Theme.s(38); implicitHeight: Theme.s(38)
        Icon { anchors.verticalCenter: parent.verticalCenter; text: action.icon; size: Theme.s(20); fill: action.filled; color: action.tone }
    }
    component Divider: Item { width: Theme.s(17); height: Theme.s(38); VSep { anchors.centerIn: parent; height: Theme.s(24) } }

    Rectangle {
        id: bar
        width: row.implicitWidth + Theme.s(16)
        height: row.implicitHeight + Theme.s(16)
        radius: Theme.radiusWindow
        color: Theme.layer1
        border.width: 1
        border.color: Theme.line
        MouseArea { anchors.fill: parent }      // clicks here don't reach the background (which closes everything)

        Row {
            id: row
            anchors.centerIn: parent
            spacing: Theme.s(2)

            BarButton {
                id: usage
                implicitHeight: Theme.s(38)
                padding: Theme.s(10)
                spacing: Theme.s(12)
                active: OverlayState.panel === "resources"
                tooltip: active ? "" : "Performance"
                onClicked: OverlayState.togglePanel("resources")
                Repeater {
                    model: [
                        { name: "CPU", value: Resources.cpu, temp: Resources.cpuTemp, on: true },
                        { name: "GPU", value: Resources.gpu, temp: Resources.gpuTemp, on: Resources.gpuAvailable },
                        { name: "RAM", value: Resources.ram, temp: NaN, on: true }
                    ].filter(m => m.on)
                    Column {
                        required property var modelData
                        width: Theme.s(52)
                        anchors.verticalCenter: parent?.verticalCenter
                        Label { text: parent.modelData.name + (isNaN(parent.modelData.temp) ? "" : ` ${Math.round(parent.modelData.temp)}°`); color: Theme.textDim; font.pixelSize: Theme.s(11) }
                        Label { text: Math.round(parent.modelData.value * 100) + "%"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.Medium }
                    }
                }
            }
            Divider {}
            ActionIcon { icon: "screenshot_region"; tooltip: "Screenshot region"; onClicked: Capture.run("shotRegion") }
            ActionIcon { visible: !Recorder.recording; icon: "capture"; tooltip: "Record screen"; onClicked: Capture.run("record") }
            BarButton {
                visible: Recorder.recording
                implicitHeight: Theme.s(38); padding: Theme.s(8)
                tooltip: "Stop recording"
                onClicked: Recorder.stop()
                Icon { anchors.verticalCenter: parent.verticalCenter; text: "stop_circle"; fill: true; size: Theme.s(20); color: Theme.error }
                Label { anchors.verticalCenter: parent.verticalCenter; text: Capture.time; color: Theme.error }
            }
            PanelButton { panel: "recorder"; icon: "more_horiz"; title: "More capture options" }
            Divider {}
            PanelButton {
                id: soundButton
                panel: "volumeMixer"; icon: Audio.sinkMuted ? "volume_off" : "volume_up"
                title: `Sound ${Math.round(Audio.volume * 100)}% · scroll to change`
                WheelHandler { parent: soundButton; acceptedDevices: PointerDevice.AllDevices; onWheel: w => Audio.setVolume(Audio.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)) }
            }
            PanelButton { panel: "fpsLimiter"; icon: "speed" }
            PanelButton { panel: "notes"; icon: "note_stack" }
            PanelButton { panel: "screen"; icon: "point_scan"; title: "On screen" }
            Divider {}
            SystemClock { id: clock; precision: SystemClock.Minutes }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: Theme.s(4); rightPadding: Theme.s(10)
                text: Qt.formatTime(clock.date, "HH:mm"); color: Theme.textHi; font.pixelSize: Theme.s(18); font.weight: Font.Medium
            }
            Row {
                id: charge
                visible: root.battery?.isLaptopBattery ?? false
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: Theme.s(10)
                spacing: Theme.s(2)
                readonly property bool charging: root.battery?.state === UPowerDeviceState.Charging
                readonly property real level: root.battery?.percentage ?? 0
                readonly property color tone: level < 0.15 && !charging ? Theme.error : Theme.text
                Icon { text: charge.charging ? "bolt" : "battery_full"; fill: true; size: Theme.s(18); color: charge.tone; anchors.verticalCenter: parent.verticalCenter }
                Label { text: Math.round(charge.level * 100) + "%"; color: charge.tone; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    // Panel above its button, never past the ends of the bar
    Rectangle {
        id: popup
        readonly property bool shown: OverlayState.panel !== ""
        readonly property Item button: OverlayState.panel === "resources" ? usage
            : Array.from(row.children).find(c => c.panel === OverlayState.panel) ?? null
        visible: shown
        width: Theme.s(360)
        height: Math.min(root.maxPanelHeight, body.implicitHeight + Theme.s(28))
        x: button ? Math.round(Math.max(0, Math.min(bar.width - width, row.x + button.x + button.width / 2 - width / 2))) : 0
        y: -height - Theme.s(8)
        radius: Theme.radiusWindow
        color: Theme.layer1
        border.width: 1
        border.color: Theme.line
        MouseArea { anchors.fill: parent }
        Flickable {
            anchors { fill: parent; margins: Theme.s(14) }
            contentHeight: body.implicitHeight
            interactive: contentHeight > height
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            PanelContent { id: body; width: parent.width; panel: root.visible ? OverlayState.panel : "" }
        }
    }
}
