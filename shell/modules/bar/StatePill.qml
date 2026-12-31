import QtQuick
import qs.common
import qs.common.widgets

// State with text on the bar (recording, song, camera): tinted background, a bit lower than the bar buttons.
BarButton {
    property color tone
    anchors.verticalCenter: parent?.verticalCenter
    implicitHeight: Theme.s(24)
    padding: Theme.s(7)
    spacing: Theme.s(5)
    radius: Theme.radiusSmall
    baseColor: Qt.rgba(tone.r, tone.g, tone.b, 0.16)
}
