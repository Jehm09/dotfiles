import QtQuick
import qs.common
import qs.common.widgets

// Sección de una página: título con ícono arriba (y acciones a la derecha) y una tarjeta con sus filas.
// Las secciones con título aparecen en "On this page".
Column {
    id: root
    property string icon
    property string title
    property string subtitle
    readonly property bool isSection: title !== ""
    default property alias content: body.data
    property alias actions: actionsRow.data
    width: parent?.width ?? 0
    spacing: Theme.s(8)

    Item {
        visible: root.title !== ""
        width: parent.width; height: Theme.s(28)
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.s(10)
            Icon { text: root.icon; color: Theme.primary; size: Theme.s(19); anchors.verticalCenter: parent.verticalCenter }
            Label { text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
            Label { text: root.subtitle; visible: text !== ""; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
        }
        Row { id: actionsRow; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: Theme.s(6) }
    }
    Rectangle {
        width: parent.width
        implicitHeight: body.implicitHeight + Theme.s(8)
        radius: Theme.radiusCard
        color: Theme.layer1
        border.width: 1
        border.color: Theme.line
        Column {
            id: body
            x: Theme.s(14); y: Theme.s(4)
            width: parent.width - Theme.s(28)
            spacing: 0
        }
    }
}
