pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services

// Barra de arriba del overlay: un botón por widget (clic abre/cierra, clic derecho lo centra), hora y batería.
Rectangle {
    id: root
    readonly property var battery: UPower.displayDevice
    implicitWidth: row.implicitWidth + Theme.s(16)
    implicitHeight: row.implicitHeight + Theme.s(16)
    radius: Theme.radiusWindow
    color: Theme.layer1
    border.width: 1
    border.color: Theme.line
    opacity: OverlayState.open ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 200 } }
    MouseArea { anchors.fill: parent }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.s(4)

        Repeater {
            model: OverlayState.catalog
            delegate: BarButton {
                id: btn
                required property var modelData
                readonly property bool isOn: OverlayState.isOpen(modelData.id)
                implicitWidth: Theme.s(42); implicitHeight: Theme.s(42)
                active: isOn
                tooltip: modelData.title + (isOn ? " · right-click to center" : "")
                onClicked: m => {
                    if (m.button === Qt.RightButton) { if (isOn) OverlayState.requestCenter(modelData.id); }
                    else OverlayState.toggleWidget(modelData.id);
                }
                Icon { text: btn.modelData.icon; size: Theme.s(22); fill: btn.isOn; color: btn.isOn ? Theme.primary : Theme.textDim }
            }
        }
        VSep { anchors.verticalCenter: parent.verticalCenter }
        SystemClock { id: clock; precision: SystemClock.Minutes }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Theme.s(8); rightPadding: Theme.s(8)
            text: Qt.formatTime(clock.date, "HH:mm"); color: Theme.textHi; font.pixelSize: Theme.s(20); font.weight: Font.Medium
        }
        VSep { visible: batt.visible; anchors.verticalCenter: parent.verticalCenter }
        Row {
            id: batt
            visible: root.battery?.isLaptopBattery ?? false
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: Theme.s(8)
            spacing: Theme.s(2)
            readonly property bool charging: root.battery?.state === UPowerDeviceState.Charging
            readonly property real pct: root.battery?.percentage ?? 0
            readonly property color tone: pct < 0.15 && !charging ? Theme.error : Theme.text
            Icon { text: batt.charging ? "bolt" : "battery_full"; fill: true; size: Theme.s(20); color: batt.tone; anchors.verticalCenter: parent.verticalCenter }
            Label { text: Math.round(batt.pct * 100) + "%"; color: batt.tone; font.pixelSize: Theme.s(15); anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
