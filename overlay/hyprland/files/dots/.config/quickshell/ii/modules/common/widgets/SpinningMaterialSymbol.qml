import QtQuick

/**
 * MaterialSymbol que gira mientras `spinning` (botones que esperan algo: Check, Sync…).
 * Al parar completa la vuelta en curso. Mientras rota usa el render suavizado de Qt: el nativo
 * ajusta el glifo a los píxeles en cada cuadro y el giro se veía trabado.
 */
MaterialSymbol {
    id: root
    property bool spinning: false
    property int turnDuration: 800
    // true también mientras termina la última vuelta.
    readonly property bool rotating: root.spinning || lingerTimer.running

    renderType: root.rotating ? Text.QtRendering : Text.NativeRendering

    onSpinningChanged: if (!root.spinning) lingerTimer.restart()

    // El animator corre en el hilo de render: no avisa cuándo termina la última vuelta.
    Timer {
        id: lingerTimer
        interval: root.turnDuration
    }

    RotationAnimator on rotation {
        from: 0
        to: 360
        duration: root.turnDuration
        loops: Animation.Infinite
        alwaysRunToEnd: true
        running: root.spinning
    }
}
