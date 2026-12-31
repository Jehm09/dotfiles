import QtQuick
import qs.common
import qs.common.widgets

// Vertical level for the rail: drag or wheel to change it, the icon inside mutes, the arrow below opens its devices.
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

    implicitWidth: Theme.s(44)
    readonly property real shown: Math.max(0, Math.min(1, value))
    property real eased: shown
    Behavior on eased { enabled: !mouse.pressed && !Theme.reduceMotion; Anim { duration: Theme.ms(300) } }

    Rectangle {
        id: track
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: menuBtn.top; bottomMargin: Theme.s(2) }
        radius: width / 2
        color: mouse.containsMouse ? Theme.layer4 : Theme.layer3
        Behavior on color { ColorAnim {} }
        Rectangle {
            // At least a circle: the icon is always on it
            anchors.bottom: parent.bottom
            width: parent.width; radius: parent.radius
            height: width + (parent.height - width) * root.eased
            color: root.muted ? Theme.outlineDim : Theme.textHi
            Behavior on color { ColorAnim {} }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            preventStealing: true
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function update(y) { root.moved(Math.max(0, Math.min(1, (height - width / 2 - y) / (height - width)))); }
            onPressed: m => update(m.y)
            onPositionChanged: m => { if (pressed) update(m.y); }
            // Not a WheelHandler: it doesn't get the real mouse wheel on Wayland. 5 points per notch; Audio sets the top (150 % if amplified)
            onWheel: ev => root.moved(Math.max(0, root.value + ev.angleDelta.y / 120 * 0.05))
        }
        MouseArea {
            id: muteArea
            anchors.bottom: parent.bottom
            width: parent.width; height: width
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: root.muteToggled()
            Icon { anchors.centerIn: parent; text: root.icon; size: Theme.s(20); color: root.muted ? Theme.error : Theme.bg }
        }
        ToolTipLabel {
            text: muteArea.containsMouse ? (root.muted ? "Unmute" : "Mute") : `${root.label} · ${root.muted ? "Muted" : Math.round(root.value * 100) + "%"}`
            shown: mouse.containsMouse || mouse.pressed || muteArea.containsMouse
        }
    }
    BarButton {
        id: menuBtn
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        implicitWidth: Theme.s(36); implicitHeight: Theme.s(28)
        tooltip: root.menuTooltip
        Icon { text: "chevron_left"; size: Theme.s(20); color: Theme.textDim }
        onClicked: root.menuRequested()
    }
}
