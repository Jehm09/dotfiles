import QtQuick
import qs.common
import qs.common.widgets

// Una sección: tarjeta en la grilla de inicio o fila del riel (se transforma de una a otra).
Rectangle {
    id: root
    property var info
    property bool selected: false
    property bool railMode: false
    signal clicked()

    radius: railMode ? Theme.radiusControl : Theme.radiusCard
    color: railMode ? (selected ? Theme.layer3 : area.containsMouse ? Theme.layer2 : "transparent") : (area.containsMouse ? Theme.layer3 : Theme.layer2)
    border.width: railMode ? 0 : 1
    border.color: area.containsMouse ? Theme.outlineDim : Theme.line
    Behavior on color { ColorAnim { duration: 150 } }
    scale: area.pressed ? 0.98 : 1
    Behavior on scale { Anim { duration: 150 } }

    // Riel: barra de acento a la izquierda del elegido
    Rectangle {
        visible: root.railMode
        x: 0; anchors.verticalCenter: parent.verticalCenter
        width: Theme.s(3); height: root.selected ? parent.height - Theme.s(12) : 0
        radius: width / 2
        color: Theme.primary
        Behavior on height { Anim { duration: 250 } }
    }
    Rectangle {
        id: tile
        x: root.railMode ? Theme.s(8) : Theme.s(12)
        anchors.verticalCenter: parent.verticalCenter
        width: root.railMode ? Theme.s(22) : Theme.s(36); height: width
        radius: Theme.radiusControl
        color: root.railMode ? "transparent" : Theme.layer3
        Behavior on width { Anim { duration: 420 } }
        Behavior on x { Anim { duration: 420 } }
        Icon {
            anchors.centerIn: parent
            text: root.info.icon
            size: root.railMode ? Theme.s(18) : Theme.s(20)
            fill: root.selected
            color: !root.railMode || root.selected ? Theme.primary : Theme.textDim
        }
    }
    Column {
        anchors { left: tile.right; leftMargin: root.railMode ? Theme.s(10) : Theme.s(12); right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(2)
        Label {
            width: parent.width
            text: root.info.title
            color: root.railMode && !root.selected ? Theme.text : Theme.textHi
            font.pixelSize: Theme.s(13.5)
            font.weight: root.railMode && !root.selected ? Font.Normal : Font.Medium
            rightPadding: root.info.isNew ? newChip.width + Theme.s(6) : 0
        }
        Label {
            width: parent.width
            visible: !root.railMode
            text: root.info.sub ?? ""
            color: Theme.textDim
            font.pixelSize: Theme.s(11.5)
        }
    }
    // Secciones nuevas: etiqueta NEW
    Rectangle {
        id: newChip
        visible: !!root.info.isNew
        anchors { right: parent.right; rightMargin: Theme.s(10) }
        y: root.railMode ? (parent.height - height) / 2 : Theme.s(10)
        width: newLabel.implicitWidth + Theme.s(10); height: Theme.s(17); radius: Theme.s(5)
        color: Theme.primaryContainer
        Label { id: newLabel; anchors.centerIn: parent; text: "NEW"; color: Theme.textOnPrimaryContainer; font.pixelSize: Theme.s(9.5); font.weight: Font.Bold; font.letterSpacing: Theme.s(0.5) }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
