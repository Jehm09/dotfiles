pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Pasos de una tarea larga (actualizar paquetes, actualizar el shell): hecho (check), en curso (spinner) y pendiente
// (círculo), unidos por una línea. steps: [{ label, hint? }]; current: índice del paso en curso.
Column {
    id: root
    property var steps: []
    property int current: 0

    Repeater {
        model: root.steps
        delegate: Item {
            id: step
            required property var modelData
            required property int index
            readonly property bool done: index < root.current
            readonly property bool active: index === root.current
            width: root.width
            height: Theme.s(30)
            // Línea hacia el paso siguiente
            Rectangle {
                visible: step.index < root.steps.length - 1
                x: Theme.s(10) - width / 2; y: Theme.s(15) + Theme.s(9)
                width: Theme.s(2); height: Theme.s(30) - Theme.s(18)
                radius: width / 2
                color: step.done ? Theme.primary : Theme.outlineDim
            }
            Item {
                id: marker
                width: Theme.s(20); height: Theme.s(20)
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    visible: step.done
                    anchors.fill: parent; radius: width / 2
                    color: Theme.primary
                    Icon { anchors.centerIn: parent; text: "check"; size: Theme.s(14); fill: true; color: Theme.textOnPrimary }
                }
                Spinner { visible: step.active; anchors.centerIn: parent; size: Theme.s(18); color: Theme.primary }
                Rectangle {
                    visible: !step.done && !step.active
                    anchors.centerIn: parent
                    width: Theme.s(16); height: width; radius: width / 2
                    color: "transparent"; border.width: Theme.s(2); border.color: Theme.outlineDim
                }
            }
            Row {
                anchors { left: marker.right; leftMargin: Theme.s(12); right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(8)
                Label {
                    id: label
                    anchors.verticalCenter: parent.verticalCenter
                    text: step.modelData.label
                    font.weight: step.active ? Font.DemiBold : Font.Normal
                    color: step.done || step.active ? Theme.text : Theme.textDim
                }
                Label {
                    visible: step.active && !!step.modelData.hint
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - label.implicitWidth - parent.spacing
                    text: step.modelData.hint ?? ""
                    font.pixelSize: Theme.s(11.5); color: Theme.outline
                }
            }
        }
    }
}
