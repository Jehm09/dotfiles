pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Una zona de la vista previa de la barra (Settings → Bar): una pastilla por módulo.
Row {
    id: root
    property var modules: []
    property var names: ({})
    property string highlight: ""
    property bool compact: false        // solo íconos cuando no entra con nombres
    spacing: Theme.s(4)
    anchors.verticalCenter: parent?.verticalCenter
    Repeater {
        model: root.modules
        delegate: Rectangle {
            id: chip
            required property string modelData
            readonly property bool iconOnly: modelData === "start" || root.compact
            width: chipRow.implicitWidth + Theme.s(14); height: Theme.s(26)
            radius: Theme.radiusSmall
            color: root.highlight === modelData ? Theme.primaryContainer : Theme.layer2
            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: Theme.s(5)
                Icon { text: root.names[chip.modelData]?.[0] ?? "extension"; size: Theme.s(15); anchors.verticalCenter: parent.verticalCenter
                    color: chip.iconOnly ? Theme.primary : Theme.textDim }
                Label { visible: !chip.iconOnly; text: root.names[chip.modelData]?.[1] ?? chip.modelData; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
