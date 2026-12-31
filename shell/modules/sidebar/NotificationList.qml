import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Notification history: as tall as its content, up to `maxHeight`; then it scrolls.
Item {
    id: root
    property real maxHeight: Theme.s(400)
    property date now: new Date()
    implicitHeight: Math.min(maxHeight, header.height + Theme.s(8) + list.contentHeight)
    Timer { interval: 30000; running: root.visible; repeat: true; onTriggered: root.now = new Date() }

    Item {
        id: header
        width: parent.width; height: Theme.s(30)
        Label { id: title; anchors.verticalCenter: parent.verticalCenter; text: "Notifications"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
        Label { anchors { left: title.right; leftMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: Notifs.count; color: Theme.textDim }
        BarButton {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
            tooltip: "Clear all"
            Icon { text: "clear_all"; color: Theme.textDim }
            onClicked: list.clearAll()
        }
    }

    ListView {
        id: list
        anchors { top: header.bottom; topMargin: Theme.s(8); left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        spacing: Theme.s(4)
        // ScriptModel: additions and removals one at a time (with an array the list rebuilds whole and doesn't animate)
        model: ScriptModel { values: Notifs.list }
        boundsBehavior: Flickable.StopAtBounds
        // Exit: slides right and fades, then closes its gap and only then is dismissed
        // (dismissing makes the notification stop existing: animating afterwards would leave an empty card)
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            width: list.width
            property real collapse: 1
            height: card.implicitHeight * collapse
            clip: collapse < 1
            property bool leaving: false
            // batch (Clear all): only leaves; the gap doesn't close so the ones below don't rise
            property bool batch: false
            function leave(delay, batch) {
                if (leaving) return;
                leaving = true;
                row.batch = batch ?? false;
                out.delay = delay ?? 0;
                out.start();
            }
            NotificationItem {
                id: card
                width: parent.width
                notification: row.modelData
                now: root.now
                onDismissed: row.leave(0)
            }
            SequentialAnimation {
                id: out
                property int delay: 0
                PauseAnimation { duration: out.delay }
                ParallelAnimation {
                    Anim { target: card; property: "x"; to: list.width * 0.6; duration: 260; easing.bezierCurve: Theme.curveAccel }
                    NumberAnimation { target: card; property: "opacity"; to: 0; duration: 220 }
                }
                Anim { target: row; property: "collapse"; to: row.batch ? 1 : 0; duration: 220 }
                ScriptAction { script: if (!row.batch) row.modelData?.dismiss() }
            }
        }
        add: Transition { ParallelAnimation { Anim { property: "x"; from: list.width; to: 0; duration: 350 } NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 } } }
        // If a new entry cuts another's entrance animation, the displaced one ends visible and in place
        displaced: Transition { ParallelAnimation { Anim { property: "y"; duration: 300 } Anim { property: "x"; to: 0; duration: 300 } NumberAnimation { property: "opacity"; to: 1; duration: 200 } } }

        // Clear all: the visible ones leave in cascade without closing their gap (otherwise the ones below rise and
        // stay still until the end); when the last one leaves they're all dismissed together
        function clearAll() {
            let delay = 0;
            for (let i = 0; i < count; i++) {
                const it = itemAtIndex(i);
                if (it && it.y + it.height > contentY && it.y < contentY + height) { it.leave(delay, true); delay += 45; }
            }
            clearRest.items = [...Notifs.list];
            clearRest.interval = delay + 300;
            clearRest.restart();
        }
        Timer { id: clearRest; property var items: []; onTriggered: { for (const n of items) n?.dismiss(); items = []; } }
    }
}
