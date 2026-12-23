import QtQuick
import qs.common
import qs.common.widgets

// Número de los relojes (grados, máx/mín) que cuenta del valor viejo al nuevo (mockup 36). format: "%1°", etc.
Label {
    id: root
    property real value: 0
    property string format: "%1"
    property real shown: value
    Behavior on shown { Anim { duration: Math.round(700 * Theme.motion) } }
    text: format.arg(Math.round(shown))
    elide: Text.ElideNone
}
