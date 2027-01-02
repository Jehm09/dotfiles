import QtQuick
import QtQuick.Effects
import qs.common
import qs.common.widgets

// A tray icon that never blends into the bar. Apps send them for a dark or a light bar without asking: if most of it can't
// be told from the background, a single-ink icon is repainted in the text color and any other gets a plate behind.
// They also bring different margins: each is drawn larger or smaller so that all of them look the same size.
Item {
    id: root
    property string source
    property string fallback: "apps"
    property real size: Theme.s(17)
    // How much of its square the drawing fills (0 to 1), against the usual. Even sizes: they center on whole pixels
    readonly property real usual: 0.9
    property real filled: usual
    readonly property real drawn: 2 * Math.round(size * Math.min(1.3, usual / filled) / 2)
    implicitWidth: size
    implicitHeight: size

    // Its visible colors, read once per image: [r, g, b, a, how many pixels], from 0 to 1. Similar ones go together, so a few
    // dozen are kept instead of every pixel
    property var colors: []
    function share(list, test) {
        let yes = 0, all = 0;
        for (const c of list) { all += c[4]; if (test(c)) yes += c[4]; }
        return all ? yes / all : 0;
    }
    // With several colors it's enough that a part stands out: a white logo on a dark circle reads fine on a dark bar
    readonly property bool lost: share(colors, c => contrast(c, Theme.bg) < 2.1) > (singleInk ? 0.7 : 0.95)
    readonly property bool singleInk: {
        const solid = colors.filter(c => c[3] > 0.8);
        if (!solid.length) return true;
        const count = solid.reduce((sum, c) => sum + c[4], 0);
        const mean = [0, 1, 2].map(k => solid.reduce((sum, c) => sum + c[k] * c[4], 0) / count);
        return share(solid, c => mean.every((m, k) => Math.abs(c[k] - m) < 0.12)) > 0.97;
    }
    function luminance(r, g, b) {
        const lin = c => c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
    }
    function contrast(p, bg) {
        const over = (c, b) => c * p[3] + b * (1 - p[3]);
        const a = luminance(over(p[0], bg.r), over(p[1], bg.g), over(p[2], bg.b)), b = luminance(bg.r, bg.g, bg.b);
        return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
    }

    function doneReading() { reader.active = false; }
    onSourceChanged: { colors = []; reader.active = false; reader.active = source !== ""; }
    Loader {
        id: reader
        active: root.source !== ""
        sourceComponent: Canvas {
            width: 48; height: 48
            opacity: 0
            renderTarget: Canvas.Image
            Component.onCompleted: loadImage(root.source)
            onImageLoaded: requestPaint()
            onPaint: {
                if (!isImageLoaded(root.source)) return;
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.drawImage(root.source, 0, 0, width, height);
                const data = ctx.getImageData(0, 0, width, height).data, groups = {};
                let left = width, right = -1, top = height, bottom = -1;
                for (let i = 0; i < data.length; i += 4) {
                    if (data[i + 3] <= 40) continue;
                    const key = (data[i] >> 4) << 12 | (data[i + 1] >> 4) << 8 | (data[i + 2] >> 4) << 4 | data[i + 3] >> 4;
                    const group = groups[key] ?? (groups[key] = [0, 0, 0, 0, 0]);
                    for (let k = 0; k < 4; k++) group[k] += data[i + k] / 255;
                    group[4]++;
                    const x = (i / 4) % width, y = Math.floor(i / 4 / width);
                    left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); bottom = Math.max(bottom, y);
                }
                root.colors = Object.values(groups).map(g => [g[0] / g[4], g[1] / g[4], g[2] / g[4], g[3] / g[4], g[4]]);
                root.filled = right >= 0 ? Math.sqrt((right - left + 1) * (bottom - top + 1)) / width : root.usual;
                Qt.callLater(root.doneReading);
            }
        }
    }

    Rectangle {
        anchors { fill: parent; margins: -Theme.s(2) }
        visible: root.lost && !root.singleInk
        radius: Theme.radiusSmall
        color: Theme.textDim
    }
    // A drawing that reaches the edge (a full circle) has no room to be smoothed and comes out with flat sides: it's drawn
    // four times larger with a margin around, and that is what gets shrunk
    readonly property bool edgeToEdge: filled > 0.97
    Item {
        id: frame
        anchors.centerIn: parent
        width: root.drawn + 2; height: width
        visible: !tinted.active
        layer.enabled: root.edgeToEdge
        layer.smooth: true; layer.mipmap: true
        layer.textureSize: Qt.size(width * 4, height * 4)
        AppIcon { id: icon; anchors.centerIn: parent; size: root.drawn; source: root.source; fallback: root.fallback; readyMadeSize: root.edgeToEdge ? 64 : 24 }
    }
    Loader {
        id: tinted
        anchors.fill: frame
        active: root.lost && root.singleInk
        sourceComponent: MultiEffect {
            source: frame
            brightness: 1
            colorization: 1; colorizationColor: Theme.text
        }
    }
}
