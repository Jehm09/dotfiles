pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.common.widgets
import qs.services

// Apagado por temperatura (mockup 27 C): cuenta regresiva en todas las pantallas, encima de todo (también de
// pantalla completa). Cancel la detiene y deja ese nivel en pausa 5 min; Esc también cancela.
Variants {
    model: Quickshell.screens

    LazyLoader {
        id: loader
        required property var modelData
        active: Thermal.countdownInfo !== null

        PanelWindow {
            id: win
            screen: loader.modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:thermal"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"
            readonly property var info: Thermal.countdownInfo ?? ({})

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.6)
            }
            Rectangle {
                id: card
                anchors.centerIn: parent
                width: Theme.s(440); height: col.implicitHeight + Theme.s(44)
                radius: Theme.s(16)
                color: Theme.layer1
                border.width: 1; border.color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.35)
                focus: true
                Keys.onEscapePressed: Thermal.cancelCountdown()
                Component.onCompleted: forceActiveFocus()
                Column {
                    id: col
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.s(22) }
                    spacing: Theme.s(6)
                    // Número con el aro que se vacía
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Theme.s(86); height: width
                        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: Theme.s(5); border.color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.25) }
                        Shape {
                            id: arc
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            property real sweep: 360 * Thermal.countdown / 5
                            Behavior on sweep { NumberAnimation { duration: 950 } }
                            ShapePath {
                                strokeColor: Theme.error; strokeWidth: Theme.s(5); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                                PathAngleArc { centerX: arc.width / 2; centerY: arc.height / 2; radiusX: arc.width / 2 - Theme.s(2.5); radiusY: radiusX; startAngle: -90; sweepAngle: arc.sweep }
                            }
                        }
                        Label { anchors.centerIn: parent; text: Math.max(0, Thermal.countdown); color: Theme.error; font.pixelSize: Theme.s(36); font.weight: Font.Bold }
                    }
                    Item { width: 1; height: Theme.s(6) }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: `${win.info.sensor ?? "CPU"} at ${win.info.value ?? "—"} °C — shutting down`
                        color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.DemiBold
                    }
                    Label {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: win.info.test ? "This is a test: nothing will turn off."
                            : "Something is wrong with the cooling. The PC turns off in 5 seconds to protect itself."
                        color: Theme.textDim; font.pixelSize: Theme.s(12.5)
                    }
                    Item { width: 1; height: Theme.s(10) }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.s(8)
                        BarButton {
                            implicitHeight: Theme.s(32); padding: Theme.s(14); baseColor: Theme.layer2
                            onClicked: Thermal.cancelCountdown()
                            Label { text: "Cancel"; anchors.verticalCenter: parent.verticalCenter }
                        }
                        BarButton {
                            visible: !win.info.test
                            implicitHeight: Theme.s(32); padding: Theme.s(14); baseColor: Theme.error
                            onClicked: Thermal.shutdownNow()
                            Label { text: "Shut down now"; color: Theme.textOnError; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
            }
        }
    }
}
