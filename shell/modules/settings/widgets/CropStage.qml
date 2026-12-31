import QtQuick
import qs.common
import qs.common.widgets

// Round framing over an image (cooler screen, user picture): the circle is dragged, zoom
// (slider or wheel) makes it smaller. `crop` is in original pixels: { x, y, size, w, h }.
Rectangle {
    id: stage
    property string path
    property real srcW: 0
    property real srcH: 0
    property bool busy: false
    property real zoom: 1
    property real cxN: 0.5              // circle center, as a fraction of the original
    property real cyN: 0.5

    // Square side (original px) and center, without leaving the image
    readonly property real side: Math.min(srcW, srcH) / zoom
    readonly property real cx: Math.max(side / 2, Math.min(srcW - side / 2, cxN * srcW))
    readonly property real cy: Math.max(side / 2, Math.min(srcH - side / 2, cyN * srcH))
    readonly property var crop: srcW ? { x: Math.round(cx - side / 2), y: Math.round(cy - side / 2), size: Math.round(side), w: srcW, h: srcH } : ({})

    function reset() { zoom = 1; cxN = 0.5; cyN = 0.5; }
    // Goes back to a saved framing if it's the same image (same size)
    function restore(c) {
        if (!c || !(c.size > 0) || c.w !== srcW || c.h !== srcH) return;
        zoom = Math.min(srcW, srcH) / c.size;
        cxN = (c.x + c.size / 2) / srcW; cyN = (c.y + c.size / 2) / srcH;
    }

    radius: Theme.radiusControl; color: Qt.darker(Theme.layer1, 1.4); clip: true
    readonly property real k: srcW ? Math.min(width / srcW, height / srcH) : 1
    Item {
        id: img
        anchors.centerIn: parent
        width: stage.srcW * stage.k; height: stage.srcH * stage.k
        AnimatedImage { anchors.fill: parent; source: stage.path ? "file://" + stage.path : ""; playing: false; cache: false; asynchronous: true }
        // Outside the circle, darkened: a huge border around it
        Rectangle {
            readonly property real d: stage.side * stage.k
            readonly property real b: Theme.s(1400)
            visible: stage.srcW > 0
            x: stage.cx * stage.k - d / 2 - b; y: stage.cy * stage.k - d / 2 - b
            width: d + 2 * b; height: width; radius: width / 2
            color: "transparent"; border.width: b; border.color: Qt.rgba(0.04, 0.04, 0.05, 0.62)
        }
        Rectangle {
            readonly property real d: stage.side * stage.k
            visible: stage.srcW > 0
            x: stage.cx * stage.k - d / 2; y: stage.cy * stage.k - d / 2
            width: d; height: d; radius: d / 2
            color: "transparent"; border.width: Theme.s(2); border.color: Theme.primary
            MouseArea {
                property point last
                anchors.fill: parent; preventStealing: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: m => last = mapToItem(img, m.x, m.y)
                onPositionChanged: m => {
                    const p = mapToItem(img, m.x, m.y);
                    stage.cxN = Math.max(0, Math.min(1, (stage.cx + (p.x - last.x) / stage.k) / stage.srcW));
                    stage.cyN = Math.max(0, Math.min(1, (stage.cy + (p.y - last.y) / stage.k) / stage.srcH));
                    last = p;
                }
            }
            Label { anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: Theme.s(4) } text: "drag"; color: Theme.textDim; font.pixelSize: Theme.s(10.5) }
        }
    }
    WheelHandler { acceptedDevices: PointerDevice.AllDevices; onWheel: ev => stage.zoom = Math.max(1, Math.min(3, stage.zoom + (ev.angleDelta.y > 0 ? 0.1 : -0.1))) }
    Spinner { anchors.centerIn: parent; visible: stage.busy; size: Theme.s(28) }
}
