import QtQuick
import qs.common
import qs.common.widgets

// Fila de ajuste: ícono opcional, nombre y descripción a la izquierda, el control a la derecha.
// `pending`: la opción ya está en el diseño pero todavía no hace nada (marca "Soon" y control apagado).
Item {
    id: root
    property string icon
    property string label
    property string description
    property bool divider: true
    property bool pending: false
    default property alias control: slot.data
    width: parent?.width ?? 0
    implicitHeight: Math.max(Theme.s(52), texts.implicitHeight + Theme.s(18), slot.childrenRect.height + Theme.s(14))

    Rectangle { visible: root.divider; width: parent.width; height: 1; color: Theme.line }
    Icon {
        id: lead
        visible: root.icon !== ""
        width: visible ? Theme.s(32) : 0
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon; color: Theme.textDim; size: Theme.s(19)
    }
    Column {
        id: texts
        anchors { left: lead.right; right: slot.left; rightMargin: Theme.s(16); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(2)
        Row {
            spacing: Theme.s(8)
            Label { text: root.label; color: Theme.text; font.pixelSize: Theme.s(13.5); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            Rectangle {
                visible: root.pending
                anchors.verticalCenter: parent.verticalCenter
                width: soon.implicitWidth + Theme.s(10); height: Theme.s(17); radius: height / 2
                color: Theme.layer3
                Label { id: soon; anchors.centerIn: parent; text: "Soon"; color: Theme.textDim; font.pixelSize: Theme.s(10); font.weight: Font.DemiBold }
            }
        }
        Label { width: parent.width; visible: text !== ""; text: root.description; color: Theme.textDim; font.pixelSize: Theme.s(12); wrapMode: Text.WordWrap; elide: Text.ElideNone }
    }
    Item {
        id: slot
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: childrenRect.width
        height: childrenRect.height
        enabled: !root.pending
        opacity: root.pending ? 0.45 : 1
    }
}
