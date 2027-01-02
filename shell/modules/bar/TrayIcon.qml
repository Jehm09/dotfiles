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

    // Its visible pixels, [r, g, b, a] from 0 to 1, read once per image
    property var pixels: []
    // With several colors it's enough that a part stands out: a white logo on a dark circle reads fine on a dark bar
    readonly property bool lost: pixels.length > 0 && pixels.filter(p => contrast(p, Theme.bg) < 2.1).length > pixels.length * (singleInk ? 0.7 : 0.95)
    readonly property bool singleInk: {
        const solid = pixels.filter(p => p[3] > 0.8);
        if (!solid.length) return true;
        const mean = [0, 1, 2].map(c => solid.reduce((sum, p) => sum + p[c], 0) / solid.length);
        return solid.filter(p => mean.every((m, c) => Math.abs(p[c] - m) < 0.12)).length > solid.length * 0.97;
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
    onSourceChanged: { pixels = []; reader.active = false; reader.active = source !== ""; }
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
                const data = ctx.getImageData(0, 0, width, height).data, found = [];
                let left = width, right = -1, top = height, bottom = -1;
                for (let i = 0; i < data.length; i += 4) {
                    if (data[i + 3] <= 40) continue;
                    found.push([data[i] / 255, data[i + 1] / 255, data[i + 2] / 255, data[i + 3] / 255]);
                    const x = (i / 4) % width, y = Math.floor(i / 4 / width);
                    left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); bottom = Math.max(bottom, y);
                }
                root.pixels = found;
                root.filled = found.length ? Math.sqrt((right - left + 1) * (bottom - top + 1)) / width : root.usual;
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
        visible: !tinted.visible
        layer.enabled: root.edgeToEdge
        layer.smooth: true; layer.mipmap: true
        layer.textureSize: Qt.size(width * 4, height * 4)
        AppIcon { id: icon; anchors.centerIn: parent; size: root.drawn; source: root.source; fallback: root.fallback; readyMadeSize: root.edgeToEdge ? 64 : 24 }
    }
    MultiEffect {
        id: tinted
        anchors.fill: frame
        source: frame
        visible: root.lost && root.singleInk
        brightness: 1
        colorization: 1; colorizationColor: Theme.text
    }
}
