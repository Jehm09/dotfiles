import QtQuick
import qs.common

// One floating card of the sidebar. Slides in from the screen edge (`order` staggers it), folds away with its
// gap when it has nothing to show (`present`) and animates when its content changes size.
Item {
    id: root
    default property alias content: holder.data
    property bool entered: false
    property bool present: true
    property int order: 0
    property real padding: Theme.s(14)
    property bool framed: true
    property bool animateHeight: true
    readonly property real gap: Theme.s(12)
    // Rounder than a card inside a panel: it floats on its own
    readonly property real radius: Math.round(Theme.radiusWindow * 1.5)
    property real contentHeight: holder.childrenRect.height
    property real shownHeight: contentHeight
    Behavior on shownHeight { enabled: root.entered && root.animateHeight && !Theme.reduceMotion; Anim { duration: 300 } }
    property real reveal: present ? 1 : 0
    Behavior on reveal { enabled: root.entered && !Theme.reduceMotion; Anim { duration: 350 } }

    height: (card.height + gap) * reveal
    visible: reveal > 0

    Rectangle {
        id: card
        width: root.width
        height: root.shownHeight + root.padding * 2
        radius: root.radius
        color: root.framed ? Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, Math.min(1, Theme.panelOpacity + 0.01)) : "transparent"
        border.width: root.framed ? 1 : 0
        border.color: Theme.line
        clip: true
        opacity: root.reveal * (root.entered || !Theme.reduceMotion ? 1 : 0)
        Behavior on opacity { enabled: Theme.reduceMotion; NumberAnimation { duration: 200 } }

        // A click on the card itself doesn't reach the area behind, which closes the sidebar
        MouseArea { anchors.fill: parent }
        Item {
            id: holder
            x: root.padding; y: root.padding
            width: parent.width - root.padding * 2
            height: root.contentHeight
        }

        transform: Translate {
            x: root.entered || Theme.reduceMotion ? 0 : root.width + Theme.s(24)
            Behavior on x { SequentialAnimation { PauseAnimation { duration: root.order * 30 } Anim { duration: 340 } } }
        }
    }
}
