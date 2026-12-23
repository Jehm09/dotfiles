import QtQuick
import qs.common

// Hora (relojes y barra) con dígitos que ruedan (mockup 36): solo rueda el que cambia y, si cambian varios, el de la
// derecha va primero. Los dígitos son tabulares, así la hora no baila de ancho.
Row {
    id: root
    property string text: ""
    property color color: Theme.textHi
    property real pixelSize: Theme.textSize
    property int weight: Font.Normal
    property real letterSpacing: 0
    property int renderType: Text.QtRendering
    spacing: letterSpacing

    Repeater {
        model: root.text.length
        SwapText {
            required property int index
            text: root.text.charAt(index)
            mode: "roll"
            delay: (root.text.length - 1 - index) * 70
            color: root.color
            pixelSize: root.pixelSize
            weight: root.weight
            renderType: root.renderType
        }
    }
}
