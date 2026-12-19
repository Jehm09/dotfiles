import QtQuick
import qs.common
import qs.common.widgets

// Botón cuadrado para elegir un ícono (glyph de Material Symbols o contenido propio).
Rectangle {
    id: root
    property string glyph
    property bool selected: false
    default property alias content: holder.data
    signal picked
    width: Theme.s(38); height: Theme.s(38)
    radius: Theme.radiusControl
    color: selected ? Theme.primaryContainer : area.containsMouse ? Theme.layer3 : Theme.layer2
    border.width: 1; border.color: selected ? Theme.primary : Theme.line
    Behavior on color { ColorAnim { duration: 150 } }
    Behavior on border.color { ColorAnim { duration: 150 } }
    Item { id: holder; anchors.fill: parent }
    Icon { visible: root.glyph !== ""; anchors.centerIn: parent; text: root.glyph; fill: true; size: Theme.s(18); color: root.selected ? Theme.primary : Theme.textDim }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.picked() }
}
