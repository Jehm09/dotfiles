import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// Solo visible mientras se graba la pantalla: punto rojo que late + tiempo, con el mismo estilo
// que el resto de la barra. Al pasar el mouse el punto pasa a "stop"; clic detiene la grabación.
MouseArea {
    id: root
    readonly property bool hovered: containsMouse // lo lee StyledToolTip
    visible: ScreenRecorder.recording
    implicitWidth: rowLayout.implicitWidth + 10 * 2
    implicitHeight: Appearance.sizes.barHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: ScreenRecorder.stop()

    Rectangle {
        anchors {
            fill: parent
            topMargin: 4
            bottomMargin: 4
        }
        radius: Appearance.rounding.full
        color: root.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        spacing: 6

        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: Appearance.font.pixelSize.large
            implicitHeight: Appearance.font.pixelSize.large

            Rectangle {
                visible: !root.containsMouse
                anchors.centerIn: parent
                width: 10
                height: 10
                radius: width / 2
                color: Appearance.colors.colError

                SequentialAnimation on opacity {
                    running: root.visible && !root.containsMouse
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 800; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 800; easing.type: Easing.InOutSine }
                }
            }

            MaterialSymbol {
                visible: root.containsMouse
                anchors.centerIn: parent
                fill: 1
                text: "stop_circle"
                iconSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colError
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignVCenter
            text: ScreenRecorder.formatElapsed(ScreenRecorder.elapsedSeconds)
            font.pixelSize: Appearance.font.pixelSize.small
            font.features: { "tnum": 1 }
            color: Appearance.colors.colOnLayer1
        }
    }

    StyledToolTip {
        text: Translation.tr("Recording the screen — click to stop")
    }
}
