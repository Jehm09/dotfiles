import QtQuick
import qs.common
import qs.common.widgets

// Número (grados, paquetes…) que cuenta del valor viejo al nuevo (mockup 36). format: "%1°", etc.
// Recién mostrado no cuenta: al aparecer (p. ej. el clima ya listo) sale directo con su valor, no desde 0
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
