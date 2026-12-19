import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Ventana emergente de Settings: oscurece la ventana y muestra una tarjeta centrada con título, botón de
// cerrar y contenido desplazable. Clic afuera o Esc la cierran.
Item {
    id: root
    property bool open: false
    property string icon
    property string title
    property string subtitle
    property real cardWidth: Theme.s(560)
    default property alias content: body.data
    signal closed()
    function close() { if (open) { open = false; closed(); } }

    parent: root.Window.contentItem
    anchors.fill: parent
    z: 2000
    visible: open || veil.opacity > 0
    onOpenChanged: {
        if (open) GlobalState.settingsModal = root;
        else if (GlobalState.settingsModal === root) GlobalState.settingsModal = null;
    }
    Component.onDestruction: if (GlobalState.settingsModal === root) GlobalState.settingsModal = null

    Rectangle {
        id: veil
        anchors.fill: parent
        color: "black"
        opacity: root.open ? 0.45 : 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: root.close(); onWheel: {} }
    }
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(root.cardWidth, parent.width - Theme.s(64))
        height: Math.min(head.height + body.implicitHeight + Theme.s(36), parent.height - Theme.s(64))
        radius: Theme.radiusWindow
        color: Theme.layer1
        border.width: 1; border.color: Theme.line
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: root.open ? 200 : 140 } }
        Behavior on scale { Anim { duration: root.open ? 300 : 160 } }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: ev => ev.accepted = false }

        Item {
            id: head
            x: Theme.s(18); y: Theme.s(14)
            width: parent.width - Theme.s(36); height: Theme.s(40)
            Icon { id: hi; visible: root.icon !== ""; width: visible ? implicitWidth : 0; text: root.icon; size: Theme.s(22); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors { left: hi.right; leftMargin: hi.visible ? Theme.s(12) : 0; right: closeBtn.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.DemiBold }
                Label { width: parent.width; visible: text !== ""; text: root.subtitle; color: Theme.textDim; font.pixelSize: Theme.s(12) }
            }
            BarButton { id: closeBtn; anchors { right: parent.right; verticalCenter: parent.verticalCenter } implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
                tooltip: "Close"; Icon { text: "close"; size: Theme.s(18) } onClicked: root.close() }
        }
        Flickable {
            anchors { top: head.bottom; topMargin: Theme.s(8); left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: Theme.s(14) }
            contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Column { id: body; x: Theme.s(18); width: parent.width - Theme.s(36); spacing: Theme.s(10) }
        }
    }
}
