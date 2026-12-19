import QtQuick
import qs.common

// Ícono de Material Symbols por nombre (ligadura).
Text {
    property real size: Theme.s(17)
    property bool fill: false
    font.family: Theme.fontIcon
    font.pixelSize: size
    font.variableAxes: ({ "FILL": fill ? 1 : 0, "wght": fill ? 500 : 400, "opsz": 20 })
    color: Theme.text
    Behavior on color { ColorAnim { duration: 180 } }
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
