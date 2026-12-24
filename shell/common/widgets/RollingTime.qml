import QtQuick
import qs.common

// Time (clocks and bar) with rolling digits: only the changed one rolls and, if several change, the
// rightmost goes first. Digits are tabular, so the time doesn't jitter in width.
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
