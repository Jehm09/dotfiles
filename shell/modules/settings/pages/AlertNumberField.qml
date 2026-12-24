pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Editable Temperature alerts number (empty = that sensor doesn't trigger the level). Click to type, mouse
// wheel by 1, Esc cancels. A separate file: changes inside an inline component aren't applied on reload.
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
    // On top of everything and without buttons: clicks go to the field, the wheel stays here and doesn't scroll the page.
    // (A WheelHandler didn't get the real mouse wheel on Wayland; MouseArea does, like the bar volume.)
    // High-resolution wheels send small steps: they add up to a "click" (120) per unit
    property real wheelAcc: 0
    MouseArea {
        id: nfHover
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        cursorShape: Qt.IBeamCursor
        onWheel: ev => {
            ev.accepted = true;
            // Without angleDelta (some pointers only send pixels): ~15 px per click
            nf.wheelAcc += ev.angleDelta.y !== 0 ? ev.angleDelta.y : ev.pixelDelta.y * 8;
            const steps = Math.trunc(nf.wheelAcc / 120);
            if (steps === 0) return;
            nf.wheelAcc -= steps * 120;
            const v = Math.max(0, Math.min(nf.maxValue, nf.value + steps));
            if (v !== nf.value) nf.edited(v);
        }
    }
}
