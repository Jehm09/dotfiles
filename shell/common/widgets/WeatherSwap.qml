import QtQuick
import QtQuick.Effects
import qs.common
import qs.common.widgets

// Ícono del clima (relojes y barra): al cambiar, el viejo se desenfoca y el nuevo aparece enfocándose (como SwapText).
Item {
    id: root
    property string name: "cloud"
    property real size: Theme.s(17)
    property color color: Theme.tertiary

    property string previous: ""
    property string current: ""
    property bool ready: false
    property real p: 1
    readonly property bool running: anim.running
    readonly property bool still: Theme.reduceMotion

    implicitWidth: size
    implicitHeight: size

    Component.onCompleted: { current = name; ready = true; }
    onNameChanged: {
        if (!ready || name === current) return;
        previous = current;
        current = name;
        if (Theme.motion <= 0) return;
        p = 0;
        anim.restart();
    }
    NumberAnimation { id: anim; target: root; property: "p"; from: 0; to: 1; duration: Math.round(560 * Theme.motion)
        easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }

    WeatherIcon {
        visible: root.running
        name: root.previous; size: root.size; color: root.color
        opacity: 1 - root.p
        scale: root.still ? 1 : 1 - 0.06 * root.p
        layer.enabled: root.running && !root.still
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 16; blur: root.p }
    }
    WeatherIcon {
        name: root.current; size: root.size; color: root.color
        opacity: root.running ? root.p : 1
        scale: root.running && !root.still ? 1.06 - 0.06 * root.p : 1
        layer.enabled: root.running && !root.still
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 16; blur: 1 - root.p }
    }
}
