pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Número editable de Temperature alerts (vacío = ese sensor no dispara el nivel). Clic para escribir, rueda del
// mouse de a 1, Esc cancela. Archivo aparte: los cambios dentro de un componente inline no se aplican al recargar.
Rectangle {
    id: nf
    property int value: 0
    property string suffix: "°"
    property int maxValue: 130
    signal edited(int v)
    width: Theme.s(60); height: Theme.s(30); radius: Theme.radiusControl
    color: nfHover.containsMouse || nfIn.activeFocus ? Theme.layer4 : Theme.layer3
    border.width: 1; border.color: nfIn.activeFocus ? Theme.primary : Theme.line
    Behavior on color { ColorAnim { duration: 120 } }
    TapHandler { onTapped: { nfIn.forceActiveFocus(); nfIn.selectAll(); } }
    Row {
        anchors.centerIn: parent
        spacing: Theme.s(1)
        TextInput {
            id: nfIn
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(Theme.s(10), contentWidth)
            text: nf.value > 0 ? String(nf.value) : ""
            color: Theme.textHi; font.family: Theme.font; font.pixelSize: Theme.s(13); font.weight: Font.Medium; font.features: { "tnum": 1 }
            validator: IntValidator { bottom: 0; top: nf.maxValue }
            selectByMouse: true
            onEditingFinished: nf.edited(Number(text) || 0)
            Keys.onEscapePressed: { text = nf.value > 0 ? String(nf.value) : ""; focus = false; }
            Label { anchors.centerIn: parent; visible: nfIn.text === "" && !nfIn.activeFocus; text: "—"; color: Theme.textDim }
        }
        Label { visible: nfIn.text !== "" || nfIn.activeFocus; text: nf.suffix; color: Theme.textDim; font.pixelSize: Theme.s(11.5); anchors.baseline: nfIn.baseline }
    }
    // Encima de todo y sin botones: los clics pasan al campo, la rueda queda acá y no desplaza la página.
    // (Un WheelHandler no recibía la rueda real del mouse en Wayland; MouseArea sí, como el volumen de la barra.)
    // Las ruedas de alta resolución mandan pasos chicos: se acumulan hasta un "clic" (120) por unidad
    property real wheelAcc: 0
    MouseArea {
        id: nfHover
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        cursorShape: Qt.IBeamCursor
        onWheel: ev => {
            ev.accepted = true;
            // Sin angleDelta (algunos punteros solo mandan píxeles): ~15 px por clic
            nf.wheelAcc += ev.angleDelta.y !== 0 ? ev.angleDelta.y : ev.pixelDelta.y * 8;
            const steps = Math.trunc(nf.wheelAcc / 120);
            if (steps === 0) return;
            nf.wheelAcc -= steps * 120;
            const v = Math.max(0, Math.min(nf.maxValue, nf.value + steps));
            if (v !== nf.value) nf.edited(v);
        }
    }
}
