import QtQuick
import qs.common
import qs.common.widgets

// Slider with its value beside it. value/from/to in real units; suffix for display ("%", "px"…).
Row {
    id: root
    property real value
    property real from: 0
    property real to: 1
    property real stepSize: 0
    property string suffix: ""
    property real displayFactor: 1
    property int decimals: 0
    // false: only reports on release (while dragging the number changes). For things the slider itself moves,
    // like the UI scale: live, everything grows under the mouse and it can't be adjusted
    property bool live: true
    property real pending: value
    signal moved(real value)
    spacing: Theme.s(10)
    // The number counts to the new value at the same pace the knob slides
    property real shownValue: value
    Behavior on shownValue { enabled: !slider.pressed && !Theme.reduceMotion; Anim { duration: Theme.ms(350) } }

    Slider {
        id: slider
        width: Theme.s(200)
        anchors.verticalCenter: parent.verticalCenter
        value: (root.value - root.from) / (root.to - root.from)
        onMoved: v => {
            let x = root.from + v * (root.to - root.from);
            if (root.stepSize > 0) x = Math.round(x / root.stepSize) * root.stepSize;
            // Without `live`: dragging only changes the number and applies on release; the wheel (not pressed), right away.
            // (Don't reset `pending` in pressedChanged: it arrives AFTER the click and the clicked value was lost)
            if (root.live || !slider.pressed) root.moved(x);
            else root.pending = x;
        }
        onPressedChanged: if (!pressed && !root.live && root.pending !== root.value) root.moved(root.pending)
    }
    // Fixed width so sliders line up across rows; grows if the text doesn't fit ("1500 ms")
    Label {
        width: Math.max(Theme.s(64), implicitWidth)
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        text: ((slider.pressed ? (root.live ? root.value : root.pending) : root.shownValue) * root.displayFactor).toFixed(root.decimals) + root.suffix
        color: Theme.textHi
    }
}
