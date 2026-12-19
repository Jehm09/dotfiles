import QtQuick
import qs.common

// Animación con la curva por defecto del shell (emphasizedDecel).
NumberAnimation {
    duration: Theme.durNormal
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Theme.curveDecel
}
