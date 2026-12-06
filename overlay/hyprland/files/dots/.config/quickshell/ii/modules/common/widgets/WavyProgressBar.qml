import QtQuick
import QtQuick.Shapes
import qs.modules.common

/**
 * Barra de progreso ondulada (Material 3 Expressive). A diferencia de StyledProgressBar { wavy }, que pinta
 * la onda en un Canvas píxel por píxel (se veía dentada en pantallas 2K), la dibuja con Shape y el
 * CurveRenderer: bordes suavizados analíticamente a cualquier resolución.
 */
Item {
    id: root
    property real value: 0              // 0..1
    property color highlightColor: Appearance.colors.colPrimary
    property color trackColor: Appearance.m3colors.m3secondaryContainer
    property real lineWidth: 5
    property real amplitude: 3
    property real wavelength: 34
    property real gap: 6
    property bool animate: true
    property real phase: 0

    implicitHeight: lineWidth + amplitude * 2 + 2

    property real visualValue: value
    Behavior on visualValue {
        animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
    }
    readonly property real fillEnd: Math.max(root.lineWidth, root.width * Math.min(1, Math.max(0, root.visualValue)))

    // La onda avanza una longitud de onda cada 1,2 s.
    FrameAnimation {
        running: root.animate && root.visible
        onTriggered: root.phase = (root.phase + frameTime * 2 * Math.PI / 1.2) % (2 * Math.PI)
    }

    readonly property var wavePoints: {
        const points = [];
        const half = root.lineWidth / 2;
        const centerY = root.height / 2;
        const end = root.fillEnd - half;
        for (let x = half; x <= end; x += 2)
            points.push(Qt.point(x, centerY + root.amplitude * Math.sin(2 * Math.PI * x / root.wavelength - root.phase)));
        points.push(Qt.point(end, centerY + root.amplitude * Math.sin(2 * Math.PI * end / root.wavelength - root.phase)));
        return points;
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.highlightColor
            strokeWidth: root.lineWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathPolyline {
                path: root.wavePoints
            }
        }
    }

    // Lo que falta: una línea recta, separada de la onda.
    Rectangle {
        x: root.fillEnd + root.gap
        width: Math.max(0, root.width - x)
        height: root.lineWidth
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        color: root.trackColor
        visible: width > 0
    }
}
