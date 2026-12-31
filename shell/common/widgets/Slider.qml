import QtQuick
import qs.common

// Desktop horizontal slider: thin track and round knob. Whoever uses it shows the value beside it
// (a bubble on top got clipped by whatever is above).
Item {
    id: root
    property real value: 0            // 0–1
    property bool wheel: false        // off on scrolling pages: the wheel meant for the page would change the setting
    property real wheelMax: 1         // volume can go past the end of the track (overamplify)
    signal moved(real value)

    implicitHeight: Theme.s(22)
    implicitWidth: Theme.s(160)
    // Clamped: an out-of-range value (e.g. 150 % when overamplification is turned off) doesn't push the knob off the track
    readonly property real shown: Math.max(0, Math.min(1, mouse.pressed ? dragValue : value))
    property real dragValue: value
    readonly property alias pressed: mouse.pressed
    // What's drawn: follows the mouse while dragging; if the value changes another way (a preset, the wheel), it slides
    property real eased: shown
    Behavior on eased { enabled: !mouse.pressed && !Theme.reduceMotion; Anim { duration: Theme.ms(350) } }

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: Theme.s(4); radius: height / 2
        color: Theme.layer4
        Rectangle { width: parent.width * root.eased; height: parent.height; radius: parent.radius; color: Theme.primary }
    }
    Rectangle {
        id: knob
        width: Theme.s(14); height: width; radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: root.eased * root.width - width / 2
        color: Theme.textHi
        scale: mouse.pressed ? 1.15 : 1
        Behavior on scale { Anim { duration: Theme.ms(150) } }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + Theme.s(10); height: width; radius: width / 2
            color: Theme.primary
            opacity: mouse.containsMouse || mouse.pressed ? 0.18 : 0
            z: -1
            Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } }
        }
    }
    MouseArea {
        id: mouse
        preventStealing: true   // dragging continues even if the mouse leaves vertically
        anchors.fill: parent
        anchors.margins: -Theme.s(4)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function update(x) { root.dragValue = Math.max(0, Math.min(1, (x - Theme.s(4)) / root.width)); root.moved(root.dragValue); }
        onPressed: m => update(m.x)
        onPositionChanged: m => { if (pressed) update(m.x); }
        onWheel: ev => { if (root.wheel) root.moved(Math.max(0, Math.min(root.wheelMax, root.value + ev.angleDelta.y / 120 * 0.05))); else ev.accepted = false; }
    }
}
