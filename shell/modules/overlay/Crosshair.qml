pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.services

// Crosshair at the center of the screen, drawn from a Valorant crosshair code (Settings → Interface →
// Overlay). When pinned it stays on top of the game and lets clicks through.
OverlayWidget {
    id: root
    widgetId: "crosshair"
    framed: false
    resizable: false
    showClickable: false
    showCenter: true
    forceClickthrough: true
    fadeWhenClickthrough: false
    minWidth: Theme.s(200)
    minHeight: hair.implicitHeight + Theme.s(16)

    Item {
        id: hair
        anchors.centerIn: parent
        // Code keys → properties (f, 0f, 1f, m, 0 are firing/profile ones: they don't apply)
        readonly property var keys: ({
            "c": "color", "u": "colorCode", "h": "outline", "o": "outlineOpacity", "t": "outlineThickness",
            "d": "centerDot", "a": "centerDotOpacity", "z": "centerDotSize",
            "0b": "innerLines", "0a": "innerLineOpacity", "0l": "innerLineLength", "0v": "innerLineVerticalLength",
            "0g": "innerLineUnbindAxes", "0t": "innerLineThickness", "0o": "innerLineOffset",
            "1b": "outerLines", "1a": "outerLineOpacity", "1l": "outerLineLength", "1v": "outerLineVerticalLength",
            "1g": "outerLineUnbindAxes", "1t": "outerLineThickness", "1o": "outerLineOffset"
        })
        readonly property var palette: ["#FFFFFF", "#00FF00", "#7FFF00", "#DFFF00", "#FFFF00", "#00FFFF", "#FF00FF", "#FF0000"]
        readonly property string defaults: "c;0;u;FFFFFF;h;1;o;0.5;t;1;d;0;a;1;z;2;0b;1;0a;0.8;0l;6;0v;6;0g;0;0t;2;0o;3;1b;1;1a;0.35;1l;2;1v;2;1g;0;1t;2;1o;10"

        // Values already resolved from the code: { color, outline, … }
        readonly property var p: {
            const out = {};
            for (const code of [defaults, Config.options.overlay.crosshair]) {
                const parts = (code ?? "").split(";");
                for (let i = 0; i + 1 < parts.length; i += 2) {
                    const key = keys[parts[i]];
                    if (key) out[key] = parts[i + 1];
                }
            }
            const num = k => parseFloat(out[k]) || 0, bool = k => out[k] === "1";
            const innerLen = num("innerLineLength"), outerLen = num("outerLineLength");
            const colorIndex = Math.round(num("color"));
            return {
                color: colorIndex === 8 ? "#" + String(out.colorCode).slice(0, 6) : (palette[colorIndex] ?? "#FFFFFF"),
                border: bool("outline") ? num("outlineThickness") : 0,
                outlineOpacity: num("outlineOpacity"),
                centerDot: bool("centerDot"), centerDotOpacity: num("centerDotOpacity"), centerDotSize: num("centerDotSize"),
                inner: { on: bool("innerLines"), opacity: num("innerLineOpacity"), h: innerLen,
                         v: bool("innerLineUnbindAxes") ? num("innerLineVerticalLength") : innerLen,
                         thickness: num("innerLineThickness"), offset: num("innerLineOffset") },
                outer: { on: bool("outerLines"), opacity: num("outerLineOpacity"), h: outerLen,
                         v: bool("outerLineUnbindAxes") ? num("outerLineVerticalLength") : outerLen,
                         thickness: num("outerLineThickness"), offset: num("outerLineOffset") }
            };
        }
        readonly property color borderColor: Qt.rgba(0, 0, 0, p.outlineOpacity)
        function tint(alpha) { const c = Qt.color(p.color); return Qt.rgba(c.r, c.g, c.b, alpha); }
        function totalOffset(line) { return p.centerDotSize / 2 + 1 + line.offset; }
        function extent(line) { return (totalOffset(line) + Math.max(line.h, line.v) + p.border) * 2; }
        implicitWidth: Math.max(p.centerDotSize + p.border * 2, extent(p.inner), extent(p.outer)) + 2
        implicitHeight: implicitWidth
        width: implicitWidth
        height: implicitHeight

        Rectangle {
            visible: hair.p.centerDot
            anchors.centerIn: parent
            width: hair.p.centerDotSize + hair.p.border * 2; height: width
            color: hair.p.color
            opacity: hair.p.centerDotOpacity
            border.width: hair.p.border; border.color: hair.borderColor
        }

        // Four inner and four outer lines, rotated; the vertical ones above the horizontal ones
        Repeater {
            model: [{ line: "inner", i: 0 }, { line: "inner", i: 1 }, { line: "inner", i: 2 }, { line: "inner", i: 3 },
                    { line: "outer", i: 0 }, { line: "outer", i: 1 }, { line: "outer", i: 2 }, { line: "outer", i: 3 }]
            delegate: Item {
                id: arm
                required property var modelData
                readonly property var line: hair.p[modelData.line]
                readonly property real length: modelData.i % 2 === 0 ? line.h : line.v
                readonly property int fix: line.thickness % 2 === 1 && modelData.i > 1 ? 1 : 0
                visible: line.on && length > 0
                anchors.fill: parent
                z: modelData.i % 2 + (modelData.line === "outer" ? 2 : 0)
                rotation: modelData.i * 90
                Rectangle {
                    x: parent.width / 2 + hair.totalOffset(arm.line) - hair.p.border + arm.fix
                    y: parent.height / 2 - height / 2
                    width: arm.length + hair.p.border * 2
                    height: arm.line.thickness + hair.p.border * 2
                    color: hair.tint(arm.line.opacity)
                    border.width: hair.p.border; border.color: hair.borderColor
                }
            }
        }
    }
}
