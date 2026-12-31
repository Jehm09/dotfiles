import QtQuick
import qs.common

// One solid card of a bar panel. `progress` 0 → 1 brings it down from behind the bar: every card starts tucked above the edge
// and ends in its place, so the stack fans out. Solid: over an app, a translucent one would show the wallpaper (xray blur).
Rectangle {
    id: root
    property real progress: 1
    property int pad: Theme.s(14)
    property bool resizes: false      // animates its height; not for content that already animates its own
    default property alias content: body.data

    implicitHeight: body.childrenRect.height + pad * 2
    height: implicitHeight
    Behavior on height { enabled: root.resizes && root.progress === 1 && !Theme.reduceMotion; Anim { duration: Theme.ms(170) } }
    color: Theme.bg
    radius: Math.round(Theme.radiusWindow * 1.4)
    border.width: 1; border.color: Theme.line
    clip: resizes
    // From the top of the window, whatever holds the card
    readonly property real travel: { let y = 0; for (let i = root; i; i = i.parent) y += i.y; return y + height; }
    transform: Translate { y: Theme.reduceMotion ? 0 : -(1 - root.progress) * root.travel }

    Item { id: body; x: root.pad; y: root.pad; width: root.width - root.pad * 2; height: root.height - root.pad * 2 }
}
