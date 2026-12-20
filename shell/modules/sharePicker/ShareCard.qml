import QtQuick
import Quickshell.Widgets
import qs.common
import qs.common.widgets

// Tarjeta elegible del selector para compartir (ventana o workspace): vista previa arriba, nombre abajo.
Item {
    id: root
    property bool selected: false
    property real previewHeight: Theme.s(104)
    property string title
    property string subtitle
    property string icon: ""            // ícono de la app (vacío: sin ícono)
    default property alias preview: box.data
    signal picked()

    implicitHeight: card.height

    // Halo de la elegida
    Rectangle {
        anchors { fill: card; margins: -Theme.s(3) }
        radius: Theme.radiusCard + Theme.s(3)
        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.15)
        opacity: root.selected ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }
    Rectangle {
        id: card
        width: parent.width
        height: box.height + meta.height + Theme.s(12)
        y: mouse.containsMouse && !Theme.reduceMotion ? -Theme.s(2) : 0
        Behavior on y { Anim { duration: 200 } }
        radius: Theme.radiusCard
        color: Theme.layer2
        border.width: 1
        border.color: root.selected ? Theme.primary : mouse.containsMouse ? Theme.outlineDim : Theme.line
        Behavior on border.color { ColorAnim { duration: 200 } }

        ClippingRectangle {
            id: box
            x: Theme.s(6); y: Theme.s(6)
            width: parent.width - Theme.s(12)
            height: root.previewHeight
            radius: Theme.s(6)
            color: Theme.layer3
        }
        Row {
            id: meta
            anchors { top: box.bottom; left: box.left; right: box.right; topMargin: Theme.s(2) }
            leftPadding: Theme.s(4); topPadding: Theme.s(6); bottomPadding: Theme.s(2)
            spacing: Theme.s(8)
            AppIcon {
                visible: root.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                size: Theme.s(20)
                source: root.icon
                fallback: "select_window"
            }
            Column {
                width: meta.width - meta.leftPadding - (root.icon !== "" ? Theme.s(28) : 0)
                Label { width: parent.width; text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(12.5); font.weight: Font.Medium; elide: Text.ElideRight }
                Label { width: parent.width; text: root.subtitle; visible: text !== ""; color: Theme.textDim; font.pixelSize: Theme.s(11); elide: Text.ElideRight }
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.picked()
        }
    }
}
