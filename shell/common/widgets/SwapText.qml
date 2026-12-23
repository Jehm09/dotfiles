import QtQuick
import QtQuick.Effects
import qs.common

// Texto que se anima al cambiar (relojes y barra; mockup 36, "Mixed"): "roll" sube el viejo y trae el nuevo desde
// abajo (números); "blur" desenfoca el viejo y enfoca el nuevo (palabras). El ancho también se anima, así lo que
// está al lado se acomoda suave. Con Reduce motion solo se funde.
Item {
    id: root
    property string text: ""
    property string mode: "blur"
    property color color: Theme.text
    property real pixelSize: Theme.textSize
    property int weight: Font.Normal
    property real letterSpacing: 0
    property int delay: 0                // para escalonar dígitos
    // La barra usa NativeRendering (como el resto de su texto); los relojes, QtRendering
    property int renderType: Text.QtRendering
    readonly property bool running: anim.running

    property string previous: ""
    property string current: ""
    property bool ready: false
    property real p: 1                   // avance del cambio, 0 → 1

    readonly property int duration: Math.round((mode === "roll" ? 480 : 560) * Theme.motion)
    implicitWidth: running ? outText.implicitWidth + (inText.implicitWidth - outText.implicitWidth) * p : inText.implicitWidth
    implicitHeight: inText.implicitHeight
    clip: mode === "roll" && running

    Component.onCompleted: { current = text; ready = true; }
    onTextChanged: {
        if (!ready || text === current) return;
        previous = current;
        current = text;
        if (duration <= 0) return;
        p = 0;
        anim.restart();
    }

    SequentialAnimation {
        id: anim
        PauseAnimation { duration: Math.round(root.delay * Theme.motion) }
        NumberAnimation { target: root; property: "p"; from: 0; to: 1; duration: root.duration
            easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
    }

    readonly property bool still: Theme.reduceMotion
    readonly property real shift: inText.implicitHeight * 0.7

    Text {
        id: outText
        visible: root.running
        text: root.previous
        opacity: 1 - root.p
        y: root.mode === "roll" && !root.still ? -root.shift * root.p : 0
        scale: root.mode === "blur" && !root.still ? 1 - 0.06 * root.p : 1
        transformOrigin: Item.Left
        color: root.color
        font.family: Theme.font
        font.pixelSize: root.pixelSize
        font.weight: root.weight
        font.letterSpacing: root.letterSpacing
        font.features: ({ "tnum": 1 })
        renderType: root.renderType
        layer.enabled: root.running && root.mode === "blur" && !root.still
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 16; blur: root.p }
    }
    Text {
        id: inText
        text: root.current
        opacity: root.running ? root.p : 1
        y: root.running && root.mode === "roll" && !root.still ? root.shift * (1 - root.p) : 0
        scale: root.running && root.mode === "blur" && !root.still ? 1.06 - 0.06 * root.p : 1
        transformOrigin: Item.Left
        color: root.color
        font: outText.font
        renderType: root.renderType
        layer.enabled: root.running && root.mode === "blur" && !root.still
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 16; blur: 1 - root.p }
    }
}
