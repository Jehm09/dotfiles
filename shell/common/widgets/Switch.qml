import QtQuick
import qs.common

// Small desktop switch. The knob slides and grows when turned on; colors transition.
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
    Behavior on color { ColorAnim { duration: 220 } }
    Behavior on border.color { ColorAnim { duration: 220 } }
    opacity: enabled ? 1 : 0.45
    Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } }

    Rectangle {
        id: knob
        readonly property real base: root.checked ? Theme.s(14) : Theme.s(10)
        width: base + (area.pressed ? Theme.s(4) : 0)
        height: area.pressed ? Theme.s(14) : base
        radius: height / 2
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? parent.width - width - Theme.s(3) : Theme.s(5) - (area.pressed ? Theme.s(2) : 0)
        color: root.checked ? Theme.textOnPrimary : Theme.textDim
        Behavior on x { Anim { duration: Theme.ms(300) } }
        Behavior on width { Anim { duration: Theme.ms(220) } }
        Behavior on height { Anim { duration: Theme.ms(220) } }
        Behavior on color { ColorAnim { duration: 220 } }
        // Halo on hover
        Rectangle {
            anchors.centerIn: parent
            width: Theme.s(26); height: width; radius: width / 2
            color: root.checked ? Theme.primary : Theme.text
            opacity: area.containsMouse ? (area.pressed ? 0.18 : 0.1) : 0
            Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } }
            z: -1
        }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggled() }
}
