import QtQuick
import qs.common

// Barra de progreso del shell: riel y relleno redondeados. `indeterminate`: un tramo que va y viene
// mientras no se sabe cuánto falta.
Rectangle {
    id: root
    property real value: 0             // 0–1
    property bool indeterminate: false
    property color fillColor: Theme.primary
    property int duration: 500          // medidores en vivo: corto
    implicitWidth: Theme.s(240)
    implicitHeight: Theme.s(6)
    radius: height / 2
    color: Theme.layer3
    clip: true

    Rectangle {
        visible: !root.indeterminate
        height: parent.height
        radius: parent.radius
        width: Math.max(height, parent.width * Math.max(0, Math.min(1, root.value)))
        color: root.fillColor
        Behavior on color { ColorAnim {} }
        Behavior on width { Anim { duration: root.duration } }
    }

    Rectangle {
        id: runner
        visible: root.indeterminate
        height: parent.height
        radius: parent.radius
        width: parent.width * 0.35
        color: root.fillColor
        SequentialAnimation on x {
            running: root.indeterminate && root.visible
            loops: Animation.Infinite
            NumberAnimation { from: -runner.width; to: root.width; duration: 1300; easing.type: Easing.InOutCubic }
        }
    }
}
