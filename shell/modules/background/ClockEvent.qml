import QtQuick
import qs.common
import qs.common.widgets

// Next event of the Glass clock: on change the current one leaves to the left and the new one comes from the right.
// Compared by title + when, so a change from "Tomorrow" to "Today" animates too.
Item {
    id: root
    property string title: ""
    property string when: ""
    property color tone: Theme.secondary
    property real k: 1

    readonly property var info: ({ title: title, when: when, tone: tone })
    property var previous: null
    property var current: info
    property bool ready: false
    property real p: 1
    readonly property bool running: anim.running
    readonly property real shift: Theme.reduceMotion ? 0 : Theme.s(40 * k)

    implicitHeight: inRow.implicitHeight
    clip: running

    Component.onCompleted: { current = info; ready = true; }
    onInfoChanged: {
        if (!ready || (info.title === current.title && info.when === current.when)) { current = info; return; }
        previous = current;
        current = info;
        if (Theme.motion <= 0) return;
        p = 0;
        anim.restart();
    }
    NumberAnimation { id: anim; target: root; property: "p"; from: 0; to: 1; duration: Math.round(520 * Theme.motion)
        easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }

    ClockEventRow { visible: root.running; data_: root.previous; width: root.width; k: root.k
        x: -root.shift * root.p; opacity: 1 - root.p }
    ClockEventRow { id: inRow; data_: root.current; width: root.width; k: root.k
        x: root.running ? root.shift * (1 - root.p) : 0; opacity: root.running ? root.p : 1 }
}
