import QtQuick
import qs.common

// Desktop clock. Drag it with the mouse anywhere on the monitor; the position is saved
// per monitor.
ClockFace {
    id: root
    x: desktopX(parent.width)
    y: desktopY(parent.height)

    // Entrance at shell startup
    appear: 0
    Component.onCompleted: appear = 1
    Behavior on appear { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
    opacity: appear

    MouseArea {
        anchors.fill: parent
        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        drag.target: root
        drag.threshold: Theme.s(4)
        drag.minimumX: 0; drag.minimumY: 0
        drag.maximumX: root.parent.width - root.width
        drag.maximumY: root.parent.height - root.height
        property bool dragged: false
        drag.onActiveChanged: if (drag.active) dragged = true
        onReleased: {
            if (!dragged) return;
            dragged = false;
            root.cfg.positions = Object.assign({}, root.cfg.positions, { [root.screenName]: [Math.round(root.x), Math.round(root.y)] });
        }
    }
}
