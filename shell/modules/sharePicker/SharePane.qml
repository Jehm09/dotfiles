import QtQuick
import qs.common

// Pestaña del selector para compartir: aparece subiendo un poco cuando se la elige.
Item {
    id: root
    property bool current: false
    property real shift: 0
    visible: current
    transform: Translate { y: root.shift }
    onCurrentChanged: if (current && !Theme.reduceMotion) enter.restart()
    ParallelAnimation {
        id: enter
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
        NumberAnimation { target: root; property: "shift"; from: Theme.s(6); to: 0; duration: 300; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
    }
}
