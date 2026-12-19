import QtQuick
import qs.common

// Etiqueta "EN VIVO" para transmisiones (reproductor sin duración). El punto late.
Rectangle {
    id: root
    property bool small: false
    implicitWidth: row.implicitWidth + Theme.s(small ? 8 : 12)
    implicitHeight: Theme.s(small ? 16 : 20)
    radius: Theme.radiusSmall
    color: Theme.error
    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.s(4)
        Rectangle {
            width: Theme.s(small ? 5 : 6); height: width; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: "white"
            SequentialAnimation on opacity {
                running: root.visible; loops: Animation.Infinite
                NumberAnimation { to: 0.3; duration: 700 }
                NumberAnimation { to: 1; duration: 700 }
            }
        }
        Text {
            text: "LIVE"
            color: "white"
            font.family: Theme.font
            font.pixelSize: Theme.s(root.small ? 9 : 11)
            font.weight: Font.Bold
            font.letterSpacing: Theme.s(0.5)
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
