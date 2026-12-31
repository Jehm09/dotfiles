import QtQuick
import qs.common

// Menu row: icon, text and shortcut on the right.
Rectangle {
    id: root
    property string icon
    property string text
    property string shortcut
    property bool danger: false
    property bool selected: false      // moved to with the keyboard
    readonly property alias hovered: mouse.containsMouse
    signal triggered()

    implicitWidth: Theme.s(240)
    implicitHeight: Theme.s(32)
    opacity: enabled ? 1 : 0.4
    radius: Theme.radiusControl
    color: selected ? Theme.primaryContainer : mouse.containsMouse ? Theme.layer3 : "transparent"
    Behavior on color { ColorAnim { duration: 100 } }
    readonly property color tint: selected ? Theme.textOnPrimaryContainer : danger && mouse.containsMouse ? Theme.error : Theme.text

    Row {
        anchors.verticalCenter: parent.verticalCenter
        x: Theme.s(10)
        spacing: Theme.s(10)
        Icon { text: root.icon; color: root.selected || root.danger && mouse.containsMouse ? root.tint : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
        Label { text: root.text; color: root.tint; anchors.verticalCenter: parent.verticalCenter }
    }
    Rectangle {
        visible: root.shortcut !== ""
        anchors.right: parent.right
        anchors.rightMargin: Theme.s(8)
        anchors.verticalCenter: parent.verticalCenter
        width: keys.implicitWidth + Theme.s(12)
        height: Theme.s(20)
        radius: Theme.s(4)
        color: root.selected ? "transparent" : Theme.layer3
        border.width: Theme.s(1)
        border.color: Theme.line
        Label { id: keys; anchors.centerIn: parent; text: root.shortcut; font.family: Theme.fontMono; font.pixelSize: Theme.s(11); color: root.selected ? root.tint : Theme.textDim }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.triggered() }
}
