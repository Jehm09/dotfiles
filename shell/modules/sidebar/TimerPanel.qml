pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.common
import qs.common.widgets
import qs.services

// Pomodoro (anillo de progreso) y cronómetro con vueltas.
Item {
    id: root
    property int mode: 0     // 0 pomodoro · 1 cronómetro

    function mmss(sec) {
        const m = Math.floor(sec / 60), s = sec % 60;
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s;
    }
    function swFmt(ms) {
        const t = Math.floor(ms / 10), cs = t % 100, s = Math.floor(t / 100) % 60, m = Math.floor(t / 6000);
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s + "." + (cs < 10 ? "0" : "") + cs;
    }

    Row {
        id: modes
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.s(4)
        Repeater {
            model: ["Pomodoro", "Stopwatch"]
            delegate: BarButton {
                required property string modelData
                required property int index
                implicitHeight: Theme.s(26); padding: Theme.s(10)
                active: root.mode === index
                Label { text: modelData; font.pixelSize: Theme.s(12); color: root.mode === index ? Theme.textHi : Theme.textDim }
                onClicked: root.mode = index
            }
        }
    }

    // ---------- pomodoro ----------
    Item {
        anchors { top: modes.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: root.mode === 0

        Item {
            id: ring
            readonly property real size: Math.min(parent.height - Theme.s(48), Theme.s(150))
            width: size; height: size
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.s(6)
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Theme.layer4; strokeWidth: Theme.s(8); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - Theme.s(6); radiusY: radiusX; startAngle: -90; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: Timers.phase === "focus" ? Theme.primary : Theme.tertiary
                    strokeWidth: Theme.s(8); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: ring.size / 2; centerY: ring.size / 2; radiusX: ring.size / 2 - Theme.s(6); radiusY: radiusX
                        startAngle: -90; sweepAngle: 360 * Timers.pomoProgress
                        Behavior on sweepAngle { NumberAnimation { duration: 250 } }
                    }
                }
            }
            Column {
                anchors.centerIn: parent
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.mmss(Timers.pomoRemaining); color: Theme.textHi; font.pixelSize: Theme.s(28); font.weight: Font.Light }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Timers.phase === "focus" ? `Focus · ${Timers.cycle % 4 + 1}/4` : Timers.phase === "break" ? "Break" : "Long break"
                    color: Theme.textDim; font.pixelSize: Theme.s(12) }
            }
        }
        Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            spacing: Theme.s(6)
            BarButton { implicitWidth: Theme.s(34); implicitHeight: Theme.s(34); tooltip: "Reset"; onClicked: Timers.pomoReset()
                Icon { text: "replay"; color: Theme.textDim } }
            BarButton { implicitWidth: Theme.s(56); implicitHeight: Theme.s(34); baseColor: Theme.primary; onClicked: Timers.pomoToggle()
                Icon { text: Timers.pomoRunning ? "pause" : "play_arrow"; fill: true; color: Theme.textOnPrimary } }
            BarButton { implicitWidth: Theme.s(34); implicitHeight: Theme.s(34); tooltip: "Skip"; onClicked: Timers.pomoSkip()
                Icon { text: "skip_next"; color: Theme.textDim } }
        }
    }

    // ---------- cronómetro ----------
    Item {
        anchors { top: modes.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: root.mode === 1

        Label {
            id: swTime
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.s(10)
            text: root.swFmt(Timers.swElapsed)
            color: Theme.textHi
            font.pixelSize: Theme.s(34)
            font.weight: Font.Light
        }
        ListView {
            anchors { top: swTime.bottom; topMargin: Theme.s(6); bottom: swButtons.top; bottomMargin: Theme.s(6); horizontalCenter: parent.horizontalCenter }
            width: Theme.s(200)
            clip: true
            model: Timers.laps
            delegate: Item {
                required property var modelData
                required property int index
                width: ListView.view.width; height: Theme.s(22)
                Label { text: "Lap " + (Timers.laps.length - index); color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                Label { anchors.right: parent.right; text: root.swFmt(modelData); font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
            }
        }
        Row {
            id: swButtons
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            spacing: Theme.s(6)
            BarButton { implicitWidth: Theme.s(34); implicitHeight: Theme.s(34); tooltip: "Reset"; onClicked: Timers.swReset()
                Icon { text: "replay"; color: Theme.textDim } }
            BarButton { implicitWidth: Theme.s(56); implicitHeight: Theme.s(34); baseColor: Theme.primary; onClicked: Timers.swToggle()
                Icon { text: Timers.swRunning ? "pause" : "play_arrow"; fill: true; color: Theme.textOnPrimary } }
            BarButton { implicitWidth: Theme.s(34); implicitHeight: Theme.s(34); tooltip: "Lap"; enabled: Timers.swRunning; onClicked: Timers.swLap()
                Icon { text: "flag"; color: Timers.swRunning ? Theme.textDim : Theme.outlineDim } }
        }
    }
}
