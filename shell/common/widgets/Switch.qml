import QtQuick
import qs.common

// Interruptor chico de escritorio.
Rectangle {
    id: root
    property bool checked: false
    signal toggled()
    implicitWidth: Theme.s(36)
    implicitHeight: Theme.s(20)
    radius: height / 2
    color: checked ? Theme.primary : Theme.layer4
    border.width: 1
    border.color: checked ? Theme.primary : Theme.outlineDim
    Behavior on color { ColorAnim { duration: 200 } }
    Rectangle {
        width: Theme.s(12) + (area.pressed ? Theme.s(3) : 0); height: Theme.s(12); radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? parent.width - width - Theme.s(4) : Theme.s(4)
        color: root.checked ? Theme.onPrimary : Theme.textDim
        Behavior on x { Anim { duration: 250 } }
        Behavior on width { NumberAnimation { duration: 120 } }
    }
    MouseArea { id: area; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toggled() }
}
