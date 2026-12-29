pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// CPU, GPU and RAM in one line, to keep an eye on them while playing.
Rectangle {
    id: root
    implicitWidth: row.implicitWidth + Theme.s(24)
    implicitHeight: Theme.s(30)
    radius: Theme.radiusControl
    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.78)
    Component.onCompleted: Resources.tempWatchers++
    Component.onDestruction: Resources.tempWatchers--

    function degrees(t) { return isNaN(t) ? "" : ` · ${Math.round(t)}°`; }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.s(14)
        Repeater {
            model: [
                { name: "CPU", value: Math.round(Resources.cpu * 100) + "%" + root.degrees(Resources.cpuTemp), on: true },
                { name: "GPU", value: Math.round(Resources.gpu * 100) + "%" + root.degrees(Resources.gpuTemp), on: Resources.gpuAvailable },
                { name: "RAM", value: Math.round(Resources.ram * 100) + "%", on: true }
            ].filter(m => m.on)
            Row {
                required property var modelData
                spacing: Theme.s(5)
                Label { text: parent.modelData.name; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                Label { text: parent.modelData.value; color: Theme.textHi; font.pixelSize: Theme.s(12) }
            }
        }
    }
}
