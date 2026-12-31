import QtQuick
import qs.common

// Share picker tab: rises a bit when it's chosen.
Item {
    id: root
    property bool current: false
    property real shift: 0
    visible: current
    transform: Translate { y: root.shift }
    onCurrentChanged: if (current && !Theme.reduceMotion) enter.restart()
    ParallelAnimation {
        id: enter
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: Theme.ms(200); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
        NumberAnimation { target: root; property: "shift"; from: Theme.s(6); to: 0; duration: Theme.ms(200); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
    }
}
