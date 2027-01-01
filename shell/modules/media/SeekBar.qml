import QtQuick
import qs.common
import qs.common.widgets

// Progress: click or drag to seek (if the player allows it)
Item {
    id: seek
    property Item card                // has `player`, `length` and `pos()`
    property bool thin: false
    property color tone: thin ? Theme.textHi : Theme.primary
    property real dragPos: -1
    readonly property real frac: card.length > 0 ? Math.min(1, (dragPos >= 0 ? dragPos : card.pos()) / card.length) : 0
    height: Theme.s(16)
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: Theme.s(seek.thin ? 3 : 4); radius: height / 2
        color: seek.thin ? Qt.rgba(Theme.textHi.r, Theme.textHi.g, Theme.textHi.b, 0.15) : Theme.layer4
        Rectangle { width: parent.width * seek.frac; height: parent.height; radius: parent.radius; color: seek.tone }
        Rectangle {
            visible: !seek.thin || seekMouse.containsMouse || seekMouse.pressed
            x: parent.width * seek.frac - width / 2; anchors.verticalCenter: parent.verticalCenter
            width: seekMouse.containsMouse || seekMouse.pressed ? Theme.s(12) : Theme.s(10); height: width; radius: width / 2
            color: seek.tone
            Behavior on width { Anim { duration: 120 } }
        }
    }
    MouseArea {
        id: seekMouse
        anchors.fill: parent
        enabled: (seek.card.player?.canSeek ?? false) && seek.card.length > 0
        hoverEnabled: true
        preventStealing: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        function at(x: real): real { return Math.max(0, Math.min(1, x / width)) * seek.card.length; }
        onPressed: m => seek.dragPos = at(m.x)
        onPositionChanged: m => { if (pressed) seek.dragPos = at(m.x); }
        onReleased: { if (seek.card.player) seek.card.player.position = seek.dragPos; seek.dragPos = -1; }
    }
}
