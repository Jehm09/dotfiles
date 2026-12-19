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
    // bare: sin la tarjeta de fondo (el contenido trae sus propias tarjetas, p. ej. el System monitor)
    property bool bare: false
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
        implicitHeight: body.implicitHeight + (root.bare ? 0 : Theme.s(8))
        radius: Theme.radiusCard
        color: root.bare ? "transparent" : Theme.layer1
        border.width: root.bare ? 0 : 1
        border.color: Theme.line
        Column {
            id: body
            x: root.bare ? 0 : Theme.s(14); y: root.bare ? 0 : Theme.s(4)
            width: parent.width - (root.bare ? 0 : Theme.s(28))
            spacing: 0
        }
    }
}
