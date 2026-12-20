import QtQuick
import QtQuick.Shapes
import qs.common

// Indicador de carga: arco vectorial (suave a cualquier tamaño, a diferencia de rotar un ícono de fuente) que
// gira y crece/se achica como el de Material. Ocupa el mismo lugar que un Icon de `size`.
Item {
    id: root
    property real size: Theme.s(17)
    property color color: Theme.text
    property bool running: visible
    implicitWidth: size
    implicitHeight: size

    // Largo del arco: va de corto a casi completo y vuelve
    property real sweep: 40
    SequentialAnimation on sweep {
        running: root.running
        loops: Animation.Infinite
        NumberAnimation { from: 40; to: 270; duration: 650; easing.type: Easing.InOutCubic }
        NumberAnimation { from: 270; to: 40; duration: 650; easing.type: Easing.InOutCubic }
    }

    Shape {
        id: shape
        anchors.centerIn: parent
        width: root.size * 0.82
        height: width
        preferredRendererType: Shape.CurveRenderer
        RotationAnimation on rotation { running: root.running; from: 0; to: 360; duration: 1100; loops: Animation.Infinite }
        ShapePath {
            strokeColor: root.color
            strokeWidth: Math.max(1.5, root.size * 0.12)
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: shape.width / 2
                centerY: shape.height / 2
                radiusX: (shape.width - Math.max(1.5, root.size * 0.12)) / 2
                radiusY: radiusX
                startAngle: -90
                sweepAngle: root.sweep
            }
        }
    }
}
