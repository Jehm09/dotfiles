import QtQuick
import qs.common
import qs.common.widgets

// Number (degrees, packages…) that counts from the old value to the new one. format: "%1°", etc.
// Freshly shown it doesn't count: when it appears (e.g. weather already loaded) it shows its value directly, not from 0
Label {
    id: root
    property real value: 0
    property string format: "%1"
    property real shown: value
    property bool settled: false
    onVisibleChanged: if (!visible) settled = false
    Timer { running: root.visible && !root.settled; interval: 1000; onTriggered: root.settled = true }
    Behavior on shown { enabled: root.settled; Anim { duration: Math.round(700 * Theme.motion) } }
    text: format.arg(Math.round(shown))
    elide: Text.ElideNone
}
