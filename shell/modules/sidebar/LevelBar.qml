import QtQuick
import qs.common
import qs.common.widgets

// Level of the controls: drag or wheel to change it, the icon inside mutes, the arrow opens its devices.
Item {
    id: root
    property real value: 0            // 0–1
    property string icon
    property string label
    property bool muted: false
    property string menuTooltip: ""
    signal moved(real value)
    signal muteToggled()
    signal menuRequested()

    implicitHeight: Theme.s(32)
    readonly property real shown: Math.max(0, Math.min(1, value))
    property real eased: shown
    Behavior on eased { enabled: !mouse.pressed && !Theme.reduceMotion; Anim { duration: Theme.ms(300) } }

    Rectangle {
        id: track
        anchors { left: parent.left; right: menuBtn.left; rightMargin: Theme.s(8) }
        height: parent.height; radius: height / 2
        color: mouse.containsMouse ? Theme.layer4 : Theme.layer3
        Behavior on color { ColorAnim {} }
        Rectangle {
            // At least a circle: the icon is always on it
            width: height + (parent.width - height) * root.eased
            height: parent.height; radius: parent.radius
            color: root.muted ? Theme.outlineDim : Theme.textHi
            Behavior on color { ColorAnim {} }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            preventStealing: true
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function update(x) { root.moved(Math.max(0, Math.min(1, (x - height / 2) / (width - height)))); }
            onPressed: m => update(m.x)
            onPositionChanged: m => { if (pressed) update(m.x); }
            // Not a WheelHandler: by default it ignores the wheel on Wayland. 5 points per notch; Audio sets the top (150 % if amplified)
            onWheel: ev => root.moved(Math.max(0, root.value + ev.angleDelta.y / 120 * 0.05))
        }
        MouseArea {
            id: muteArea
            width: height; height: parent.height
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: root.muteToggled()
            Icon { anchors.centerIn: parent; text: root.icon; size: Theme.s(18); color: root.muted ? Theme.error : Theme.bg }
        }
        ToolTipLabel {
            text: muteArea.containsMouse ? (root.muted ? "Unmute" : "Mute") : `${root.label} · ${root.muted ? "Muted" : Math.round(root.value * 100) + "%"}`
            shown: mouse.containsMouse || mouse.pressed || muteArea.containsMouse
        }
    }
    BarButton {
        id: menuBtn
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
        tooltip: root.menuTooltip
        Icon { text: "chevron_right"; size: Theme.s(20); color: Theme.textDim }
        onClicked: root.menuRequested()
    }
}
