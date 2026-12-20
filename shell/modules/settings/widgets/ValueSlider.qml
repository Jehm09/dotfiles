import QtQuick
import qs.common
import qs.common.widgets

// Slider con su valor al lado. value/from/to en unidades reales; suffix para mostrar ("%", "px"…).
Row {
    id: root
    property real value
    property real from: 0
    property real to: 1
    property real stepSize: 0
    property string suffix: ""
    property real displayFactor: 1
    property int decimals: 0
    // false: solo avisa al soltar (mientras se arrastra cambia el número). Para lo que mueve el propio slider,
    // como la escala de la interfaz: en vivo, todo se agranda bajo el mouse y no se puede ajustar
    property bool live: true
    property real pending: value
    signal moved(real value)
    spacing: Theme.s(10)
    // El número cuenta hasta el valor nuevo al mismo ritmo que se desliza la perilla
    property real shownValue: value
    Behavior on shownValue { enabled: !slider.pressed && !Theme.reduceMotion; Anim { duration: 350 } }

    Slider {
        id: slider
        width: Theme.s(200)
        anchors.verticalCenter: parent.verticalCenter
        value: (root.value - root.from) / (root.to - root.from)
        onMoved: v => {
            let x = root.from + v * (root.to - root.from);
            if (root.stepSize > 0) x = Math.round(x / root.stepSize) * root.stepSize;
            // Sin `live`: arrastrando solo cambia el número y se aplica al soltar; la rueda (sin presionar), al toque.
            // (No resetear `pending` en pressedChanged: llega DESPUÉS del clic y se perdía el valor clicado)
            if (root.live || !slider.pressed) root.moved(x);
            else root.pending = x;
        }
        onPressedChanged: if (!pressed && !root.live && root.pending !== root.value) root.moved(root.pending)
    }
    // Ancho fijo para que los sliders queden alineados entre filas; crece si el texto no entra ("1500 ms")
    Label {
        width: Math.max(Theme.s(64), implicitWidth)
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight
        text: ((slider.pressed ? (root.live ? root.value : root.pending) : root.shownValue) * root.displayFactor).toFixed(root.decimals) + root.suffix
        color: Theme.textHi
    }
}
