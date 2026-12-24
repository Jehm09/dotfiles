import QtQuick
import qs.common

// Weather icon (bar, calendar, clocks): the outlined Material glyph (Joe preferred them to the
// filled ones). Clear sun is yellow; the rest, whatever color is asked for.
Item {
    id: root
    property string name: "cloud"
    property real size: Theme.s(17)
    property color color: Theme.tertiary
    readonly property string glyph: ({ clear_day: "sunny", clear_night: "bedtime" })[name] ?? name

    implicitWidth: size
    implicitHeight: size

    Icon {
        anchors.centerIn: parent
        text: root.glyph
        size: root.size
        color: root.name === "clear_day" ? Theme.warn : root.color
    }
}
