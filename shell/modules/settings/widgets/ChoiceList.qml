pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Lista vertical de opciones con radio (dispositivos de audio, monitores…).
Column {
    id: root
    property var options: []          // [{ value, label, sub?, icon? }]
    property var value
    signal picked(var value)
    width: parent?.width ?? 0

    Repeater {
        model: root.options
        delegate: Rectangle {
            id: opt
            required property var modelData
            readonly property bool selected: modelData.value === root.value
            width: root.width; height: Theme.s(44)
            radius: Theme.radiusControl
            color: area.containsMouse ? Theme.layer2 : "transparent"
            Behavior on color { ColorAnim { duration: 150 } }
            Rectangle {
                id: radio
                x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                width: Theme.s(18); height: width; radius: width / 2
                color: "transparent"
                border.width: Theme.s(2); border.color: opt.selected ? Theme.primary : Theme.outline
                Behavior on border.color { ColorAnim { duration: 200 } }
                Rectangle { anchors.centerIn: parent; width: parent.width - Theme.s(8); height: width; radius: width / 2; color: Theme.primary
                    scale: opt.selected ? 1 : 0; Behavior on scale { Anim { duration: 250 } } }
            }
            Icon { id: oi; visible: !!opt.modelData.icon; anchors { left: radio.right; leftMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                text: opt.modelData.icon ?? ""; color: Theme.textDim }
            Column {
                anchors { left: oi.visible ? oi.right : radio.right; leftMargin: oi.visible ? Theme.s(10) : Theme.s(12); right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: opt.modelData.label; color: opt.selected ? Theme.textHi : Theme.text }
                Label { width: parent.width; visible: !!opt.modelData.sub; text: opt.modelData.sub ?? ""; color: Theme.textDim; font.pixelSize: Theme.s(11) }
            }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.picked(opt.modelData.value) }
        }
    }
}
