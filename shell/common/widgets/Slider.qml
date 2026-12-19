import QtQuick
import qs.common

// Slider horizontal de escritorio: riel delgado, perilla redonda y el valor en una burbuja al arrastrar.
Item {
    id: root
    property real value: 0            // 0–1
    property bool showBubble: true
    signal moved(real value)

    implicitHeight: Theme.s(22)
    implicitWidth: Theme.s(160)
    readonly property real shown: mouse.pressed ? dragValue : value
    property real dragValue: value

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: Theme.s(4); radius: height / 2
        color: Theme.layer4
        Rectangle { width: parent.width * root.shown; height: parent.height; radius: parent.radius; color: Theme.primary }
    }
    Rectangle {
        id: knob
        width: Theme.s(14); height: width; radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: root.shown * (root.width) - width / 2
        color: Theme.textHi
        scale: mouse.pressed ? 1.15 : 1
        Behavior on scale { Anim { duration: 150 } }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + Theme.s(10); height: width; radius: width / 2
            color: Theme.primary
            opacity: mouse.containsMouse || mouse.pressed ? 0.18 : 0
            z: -1
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
    }
    Rectangle {
        visible: root.showBubble
        opacity: mouse.pressed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        anchors.bottom: knob.top
        anchors.bottomMargin: Theme.s(6)
        x: knob.x + knob.width / 2 - width / 2
        width: Theme.s(34); height: Theme.s(20); radius: Theme.s(4)
        color: Theme.primary
        Label { anchors.centerIn: parent; text: Math.round(root.shown * 100); color: Theme.onPrimary; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: -Theme.s(4)
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function update(x) { root.dragValue = Math.max(0, Math.min(1, (x - Theme.s(4)) / root.width)); root.moved(root.dragValue); }
        onPressed: m => update(m.x)
        onPositionChanged: m => { if (pressed) update(m.x); }
    }
    WheelHandler { onWheel: ev => root.moved(Math.max(0, Math.min(1, root.value + (ev.angleDelta.y > 0 ? 0.05 : -0.05)))) }
}
