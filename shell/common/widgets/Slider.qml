import QtQuick
import qs.common

// Slider horizontal de escritorio: riel delgado y perilla redonda. El valor lo muestra quien lo usa, al lado
// (una burbuja encima quedaba recortada por lo que hay arriba).
Item {
    id: root
    property real value: 0            // 0–1
    signal moved(real value)

    implicitHeight: Theme.s(22)
    implicitWidth: Theme.s(160)
    // Acotado: un valor fuera de rango (p. ej. 150 % al apagar la sobreamplificación) no saca la perilla del riel
    readonly property real shown: Math.max(0, Math.min(1, mouse.pressed ? dragValue : value))
    property real dragValue: value
    readonly property alias pressed: mouse.pressed
    // Lo que se dibuja: sigue al mouse al arrastrar; si el valor cambia de otra forma (un preset, la rueda), se desliza
    property real eased: shown
    Behavior on eased { enabled: !mouse.pressed && !Theme.reduceMotion; Anim { duration: 350 } }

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
    MouseArea {
        id: mouse
        preventStealing: true   // el arrastre sigue aunque el mouse se salga en vertical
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
