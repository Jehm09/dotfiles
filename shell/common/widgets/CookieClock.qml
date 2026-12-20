import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.common

// Reloj de agujas sobre una forma ondulada ("cookie"). Lo usan el escritorio y el bloqueo.
Item {
    id: root
    property real size: Theme.s(220)
    property int sides: 10
    property bool showSeconds: true
    property bool showDate: true
    property color shapeColor: Theme.primaryContainer
    property color hourColor: Theme.primary
    property color minuteColor: Theme.textOnPrimaryContainer
    property color secondColor: Theme.tertiary
    // Entrada: la forma gira y crece un poco al aparecer
    property real appear: 1

    implicitWidth: size
    implicitHeight: size

    SystemClock { id: clock; precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes }
    readonly property int hours: clock.date.getHours()
    readonly property int minutes: clock.date.getMinutes()
    readonly property int seconds: clock.date.getSeconds()

    readonly property real radius: size / 2
    readonly property real amplitude: size / 60

    // --- forma ---
    Shape {
        id: cookie
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        scale: 0.9 + 0.1 * root.appear
        rotation: (1 - root.appear) * -40
        ShapePath {
            strokeWidth: 0
            fillColor: root.shapeColor
            PathPolyline {
                path: {
                    const pts = [];
                    const steps = 240;
                    const r = root.radius - root.amplitude;
                    for (let i = 0; i <= steps; i++) {
                        const a = i / steps * 2 * Math.PI;
                        const w = Math.cos(a * root.sides) * root.amplitude;
                        pts.push(Qt.point(root.radius + Math.cos(a) * (r + w), root.radius + Math.sin(a) * (r + w)));
                    }
                    return pts;
                }
            }
        }
    }

    // --- marcas: puntos en las horas, más grandes en 12/3/6/9 ---
    Repeater {
        model: 12
        Rectangle {
            required property int index
            readonly property bool major: index % 3 === 0
            readonly property real a: index / 12 * 2 * Math.PI - Math.PI / 2
            readonly property real d: root.radius * 0.74
            width: major ? root.size * 0.035 : root.size * 0.02
            height: width
            radius: width / 2
            x: root.radius + Math.cos(a) * d - width / 2
            y: root.radius + Math.sin(a) * d - height / 2
            color: root.minuteColor
            opacity: major ? 0.55 : 0.3
        }
    }

    // --- fecha: burbuja a las 3 ---
    Rectangle {
        visible: root.showDate
        width: root.size * 0.2
        height: width
        radius: width / 2
        x: root.radius + root.radius * 0.44 - width / 2
        y: root.radius - height / 2
        color: Qt.rgba(root.hourColor.r, root.hourColor.g, root.hourColor.b, 0.16)
        Text {
            anchors.centerIn: parent
            text: clock.date.getDate()
            color: root.hourColor
            font.family: Theme.font
            font.pixelSize: Math.round(root.size * 0.085)
            font.weight: Font.DemiBold
        }
    }

    // --- agujas ---
    Item {
        id: hands
        anchors.fill: parent
        rotation: (1 - root.appear) * 30

        Rectangle {
            id: hourHand
            width: root.size * 0.075
            height: root.radius * 0.5 + width / 2
            radius: width / 2
            antialiasing: true
            x: root.radius - width / 2
            y: root.radius - height + width / 2
            color: root.hourColor
            transform: Rotation {
                origin.x: hourHand.width / 2; origin.y: hourHand.height - hourHand.width / 2
                angle: (root.hours % 12 + root.minutes / 60) * 30
                Behavior on angle { RotationAnimation { duration: 600; direction: RotationAnimation.Shortest; easing.type: Easing.OutCubic } }
            }
        }
        Rectangle {
            id: minuteHand
            width: root.size * 0.045
            height: root.radius * 0.7 + width / 2
            radius: width / 2
            antialiasing: true
            x: root.radius - width / 2
            y: root.radius - height + width / 2
            color: root.minuteColor
            transform: Rotation {
                origin.x: minuteHand.width / 2; origin.y: minuteHand.height - minuteHand.width / 2
                angle: (root.minutes + root.seconds / 60) * 6
                Behavior on angle { RotationAnimation { duration: 600; direction: RotationAnimation.Shortest; easing.type: Easing.OutCubic } }
            }
        }
        Item {
            id: secondHand
            visible: root.showSeconds
            width: root.size * 0.04
            height: root.radius * 0.78
            x: root.radius - width / 2
            y: root.radius - height
            transform: Rotation {
                origin.x: secondHand.width / 2; origin.y: secondHand.height
                angle: root.seconds * 6
                Behavior on angle { RotationAnimation { duration: 300; direction: RotationAnimation.Clockwise; easing.type: Easing.OutBack; easing.overshoot: 2 } }
            }
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: parent.width; width: Math.max(2, root.size * 0.008); height: parent.height - y; color: root.secondColor; radius: width / 2 }
            Rectangle { width: parent.width; height: width; radius: width / 2; color: root.secondColor }
        }
        Rectangle {
            anchors.centerIn: parent
            width: root.size * 0.05; height: width; radius: width / 2
            color: root.shapeColor
            border.width: Math.max(2, root.size * 0.012)
            border.color: root.hourColor
        }
    }
}
