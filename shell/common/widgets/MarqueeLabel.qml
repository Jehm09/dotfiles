import QtQuick
import qs.common

// One line that slides to show all of a text that doesn't fit: one pass when it appears or changes, and for as long as the
// mouse is over it. At rest it's a normal label with its ellipsis, so nothing is drawn while nobody looks.
Item {
    id: root
    property string text
    property alias color: label.color
    property alias font: label.font
    property bool active: true                       // on screen
    property bool hovered: ownHover.hovered          // a bigger zone can set it
    readonly property bool overflows: label.implicitWidth > width + 1 && width > 0
    readonly property alias sliding: pass.running
    readonly property real gap: Theme.s(36)
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    clip: sliding

    function start() { if (active && overflows && !Theme.reduceMotion && !pass.running) pass.start(); }
    function restart() { pass.stop(); track.x = 0; Qt.callLater(start); }
    onTextChanged: restart()
    onOverflowsChanged: restart()
    onActiveChanged: restart()
    onHoveredChanged: if (hovered) start()

    HoverHandler { id: ownHover }
    Item {
        id: track
        height: parent.height
        Label { id: label; width: root.sliding ? implicitWidth : root.width; text: root.text }
        // The same text coming behind: the end of the pass looks like the start
        Label { visible: root.sliding; x: label.implicitWidth + root.gap; width: implicitWidth; text: root.text; color: label.color; font: label.font }
    }
    SequentialAnimation {
        id: pass
        PauseAnimation { duration: root.hovered ? 250 : 1200 }
        NumberAnimation { target: track; property: "x"; from: 0; to: -(label.implicitWidth + root.gap); duration: (label.implicitWidth + root.gap) / Theme.s(45) * 1000 }
        onFinished: { track.x = 0; if (root.hovered) Qt.callLater(root.start); }
    }
}
