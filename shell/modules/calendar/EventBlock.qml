import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// An event in the week: title and, if it fits, its time.
Rectangle {
    id: root
    property var ev
    property bool withTime: true
    signal clicked
    readonly property color tone: CalendarEvents.colorOf(ev)
    readonly property bool tall: withTime && height > Theme.s(36)

    radius: Theme.radiusSmall
    // Solid: over the hour lines, a translucent one would show them
    color: Theme.bg
    opacity: CalendarEvents.isRoutine(ev) && !area.containsMouse ? 0.6 : 1
    clip: true
    Rectangle { anchors.fill: parent; radius: parent.radius; color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, area.containsMouse ? 0.34 : 0.2) }
    Rectangle { x: Theme.s(3); y: Theme.s(4); width: Theme.s(3); height: parent.height - y * 2; radius: width / 2; color: root.tone }
    Column {
        x: Theme.s(10); width: parent.width - x - Theme.s(4)
        y: root.tall ? Theme.s(4) : Math.round((parent.height - height) / 2)
        Label { width: parent.width; text: CalendarEvents.titleOf(root.ev); color: Theme.textHi; font.pixelSize: Theme.s(11.5) }
        Label { visible: root.tall; width: parent.width; text: CalendarEvents.timeLabel(root.ev); color: Theme.textDim; font.pixelSize: Theme.s(11) }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
