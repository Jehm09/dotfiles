import QtQuick
import qs.common
import qs.common.widgets

// Fila que lleva a una sub-página: ícono (o el de una app en `lead`), nombre, resumen y › a la derecha.
// Toda la fila es clicable.
Item {
    id: root
    property string icon
    property string label
    property string description
    property string badge                 // etiqueta chica al lado del nombre ("plays its own")
    property bool divider: true
    property alias lead: leadSlot.data
    signal clicked()
    width: parent?.width ?? 0
    implicitHeight: Math.max(Theme.s(52), texts.implicitHeight + Theme.s(18))

    Rectangle { visible: root.divider; width: parent.width; height: 1; color: Theme.line }
    Rectangle {
        anchors { fill: parent; topMargin: Theme.s(3); bottomMargin: Theme.s(3); leftMargin: -Theme.s(8); rightMargin: -Theme.s(8) }
        radius: Theme.radiusControl
        color: Theme.text
        opacity: mouse.pressed ? 0.08 : mouse.containsMouse ? 0.04 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    Item {
        id: leadSlot
        readonly property bool used: root.icon !== "" || children.length > 1
        width: used ? Theme.s(40) : 0; height: parent.height
        Icon { visible: root.icon !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.icon; color: Theme.textDim; size: Theme.s(19) }
    }
    Column {
        id: texts
        anchors { left: leadSlot.right; right: chevron.left; rightMargin: Theme.s(16); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(2)
        Row {
            spacing: Theme.s(8)
            Label { text: root.label; color: Theme.text; font.pixelSize: Theme.s(13.5); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            Rectangle {
                visible: root.badge !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: badgeText.implicitWidth + Theme.s(12); height: Theme.s(18); radius: height / 2
                color: Theme.layer3
                Label { id: badgeText; anchors.centerIn: parent; text: root.badge; color: Theme.textDim; font.pixelSize: Theme.s(10.5); font.weight: Font.Medium }
            }
        }
        Label { width: parent.width; visible: text !== ""; text: root.description; color: Theme.textDim; font.pixelSize: Theme.s(12); wrapMode: Text.WordWrap; elide: Text.ElideNone }
    }
    Icon { id: chevron; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "chevron_right"; color: Theme.textDim; size: Theme.s(20) }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
