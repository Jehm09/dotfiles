import QtQuick
import qs.common

// Ícono del clima (barra, calendario, relojes): el glifo de Material de contorno, como en el mockup 37 (Joe los
// prefirió a los rellenos). El sol despejado va en amarillo; el resto, en el color que se pida.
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
