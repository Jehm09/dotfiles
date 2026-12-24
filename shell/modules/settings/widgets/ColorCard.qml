pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Card for a color source (wallpaper or theme): a sample with three dots and the name below.
Item {
    id: root
    property string label
    property bool selected: false
    property color background: Theme.bg
    property var colors: []
    default property alias content: preview.data
    signal picked
    width: Theme.s(132); height: Theme.s(98)

    Rectangle {
        id: preview
        width: parent.width; height: Theme.s(72)
        radius: Theme.radiusControl
        color: root.background
        border.width: root.selected ? 2 : 1
        border.color: root.selected ? Theme.primary : area.containsMouse ? Theme.outline : Theme.line
        Row {
            z: 2
            x: Theme.s(10); anchors { bottom: parent.bottom; bottomMargin: Theme.s(10) }
            spacing: -Theme.s(4)
            Repeater {
                model: root.colors
                delegate: Rectangle { required property color modelData; width: Theme.s(16); height: width; radius: width / 2; color: modelData; border.width: 1.5; border.color: root.background }
            }
        }
        Icon { z: 2; visible: root.selected; anchors { right: parent.right; top: parent.top; margins: Theme.s(6) } text: "check_circle"; fill: true; size: Theme.s(18); color: Theme.primary }
    }
    Label {
        anchors { top: preview.bottom; topMargin: Theme.s(6); left: parent.left; right: parent.right }
        text: root.label; elide: Text.ElideRight; font.pixelSize: Theme.s(12)
        color: root.selected ? Theme.textHi : Theme.text
        font.weight: root.selected ? Font.DemiBold : Font.Normal
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.picked() }
}
