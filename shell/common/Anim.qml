import QtQuick
import qs.common

// Animation with the shell's default curve (emphasizedDecel).
NumberAnimation {
    duration: Theme.durNormal
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Theme.curveDecel
}
