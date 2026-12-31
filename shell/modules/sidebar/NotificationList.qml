import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Notification history, grouped by app: the latest of each one, and the rest on a click. `implicitHeight` is what it would need; with less, it scrolls.
Item {
    id: root
    property date now: new Date()
    property var openApps: ({})       // app key → its older ones are showing
    readonly property var groups: {
        const byApp = {};
        for (const n of Notifs.list) if (n) { const k = Notifs.appKey(n); byApp[k] = [...(byApp[k] ?? []), n]; }
        return byApp;
    }
    // An app with nothing left starts folded next time
    onGroupsChanged: {
        const kept = Object.keys(openApps).filter(k => groups[k]);
        if (kept.length < Object.keys(openApps).length) openApps = kept.reduce((all, k) => Object.assign(all, { [k]: openApps[k] }), {});
    }
    readonly property var shown: Object.keys(groups).reduce((all, k) => all.concat(openApps[k] ? groups[k] : [groups[k][0]]), [])
    implicitHeight: header.height + Theme.s(8) + (list.count ? list.contentHeight : Theme.s(60))
    Timer { interval: 30000; running: root.visible; repeat: true; onTriggered: root.now = new Date() }

    Item {
        id: header
        width: parent.width; height: Theme.s(30)
        Label { id: title; anchors.verticalCenter: parent.verticalCenter; text: "Notifications"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
        Label { anchors { left: title.right; leftMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: Notifs.count || ""; color: Theme.textDim }
        BarButton {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
            visible: Notifs.count > 0
            tooltip: "Clear all"
            Icon { text: "clear_all"; color: Theme.textDim }
            onClicked: list.clearAll()
        }
    }

    Label { anchors.centerIn: list; visible: list.count === 0; text: "You're all caught up"; color: Theme.textDim }
    ListView {
        id: list
        anchors { top: header.bottom; topMargin: Theme.s(8); left: parent.left; right: parent.right; bottom: parent.bottom
            // The icons line up with the title; the hover goes a bit past it
            leftMargin: -Theme.s(10); rightMargin: -Theme.s(10) }
        clip: true
        spacing: Theme.s(4)
        // ScriptModel: additions and removals one at a time (with an array the list rebuilds whole and doesn't animate)
        model: ScriptModel { values: root.shown }
        boundsBehavior: Flickable.StopAtBounds
        // Exit: slides right and fades, then closes its gap and only then is dismissed
        // (dismissing makes the notification stop existing: animating afterwards would leave an empty card)
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            width: list.width
            property real collapse: 1
            readonly property string app: modelData ? Notifs.appKey(modelData) : ""
            readonly property var group: root.groups[app] ?? []
            readonly property bool open: !!root.openApps[app]
            // The arrow to the older ones goes on the latest, or on the last one once they show
            readonly property bool hasMore: group.length > 1 && modelData === (open ? group[group.length - 1] : group[0])
            height: (card.implicitHeight + (hasMore ? more.height : 0)) * collapse
            clip: collapse < 1
            property bool leaving: false
            property var closing: []       // what its X removes, set when pressed: one that arrives meanwhile stays
            // batch (Clear all): only leaves; the gap doesn't close so the ones below don't rise
            property bool batch: false
            function leave(delay, batch) {
                if (leaving) return;
                leaving = true;
                row.batch = batch ?? false;
                out.delay = delay ?? 0;
                out.start();
            }
            // Replaced halfway out by a newer one of its app, or the panel closed: what its X removes still goes
            Component.onDestruction: if (closing.length) Notifs.dismissSoon([...closing].reverse())
            NotificationItem {
                id: card
                width: parent.width
                notification: row.modelData
                now: root.now
                // Folded, the row stands for its whole group
                readonly property bool wholeGroup: !row.open && row.group.length > 1
                dismissTip: wholeGroup ? `Dismiss all ${row.group.length}` : "Dismiss"
                onDismissed: { row.closing = wholeGroup ? [...row.group] : [row.modelData]; row.leave(0); }
            }
            BarButton {
                id: more
                visible: row.hasMore
                x: Theme.s(54); y: card.implicitHeight - Theme.s(4)
                opacity: card.opacity
                implicitHeight: Theme.s(26); padding: Theme.s(6)
                Label { text: row.open ? "Show less" : `${row.group.length - 1} more from ${Notifs.appName(row.app)}`; color: Theme.primary; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                Icon { text: row.open ? "expand_less" : "expand_more"; size: Theme.s(16); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                onClicked: root.openApps = Object.assign({}, root.openApps, { [row.app]: !row.open })
            }
            SequentialAnimation {
                id: out
                property int delay: 0
                PauseAnimation { duration: out.delay }
                ParallelAnimation {
                    Anim { target: card; property: "x"; to: list.width * 0.6; duration: Theme.ms(260); easing.bezierCurve: Theme.curveAccel }
                    NumberAnimation { target: card; property: "opacity"; to: 0; duration: Theme.ms(220) }
                }
                Anim { target: row; property: "collapse"; to: row.batch ? 1 : 0; duration: Theme.ms(220) }
                ScriptAction { script: {
                    if (row.batch) return;
                    // Oldest first: the row itself goes last, so no other one takes its place for a moment
                    const items = [...row.closing].reverse();
                    row.closing = [];
                    for (const n of items) n?.dismiss();
                } }
            }
        }
        add: Transition { ParallelAnimation { Anim { property: "x"; from: list.width; to: 0; duration: Theme.ms(240) } NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.ms(250) } } }
        // If a new entry cuts another's entrance animation, the displaced one ends visible and in place
        displaced: Transition { ParallelAnimation { Anim { property: "y"; duration: Theme.ms(220) } Anim { property: "x"; to: 0; duration: Theme.ms(220) } NumberAnimation { property: "opacity"; to: 1; duration: Theme.ms(200) } } }

        // Clear all: the visible ones leave in cascade without closing their gap (otherwise the ones below rise and
        // stay still until the end); when the last one leaves they're all dismissed together
        function clearAll() {
            let delay = 0;
            for (let i = 0; i < count; i++) {
                const it = itemAtIndex(i);
                if (it && it.y + it.height > contentY && it.y < contentY + height) { it.leave(delay, true); delay += 45; }
            }
            clearRest.items = [...Notifs.list];
            clearRest.interval = delay + Theme.ms(260) + 40;
            clearRest.restart();
        }
        Timer { id: clearRest; property var items: []; onTriggered: { for (const n of items) n?.dismiss(); items = []; } }
    }
}
