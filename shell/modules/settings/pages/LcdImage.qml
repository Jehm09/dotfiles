import QtQuick

// The AIO image as it shows on the round screen: the chosen framing (crop { x, y, size, w, h } in
// image pixels) or, without framing, the center. Goes inside a round ClippingRectangle.
// fallback/fallbackCrop: what shows if `path` doesn't load (e.g. there's no copy yet of what's on the screen).
Item {
    id: root
    property string path
    property var crop: ({})
    property bool playing: true
    property string fallback
    property var fallbackCrop: ({})
    // Marked once: with the fallback loaded the status goes back to Ready and `path` must not be retried
    property bool missing: false
    onPathChanged: missing = false
    readonly property bool useFallback: (missing || !path) && fallback !== ""
    readonly property var box: useFallback ? fallbackCrop : crop
    readonly property bool framed: !!(box && box.size > 0 && box.w > 0)
    readonly property real k: framed ? width / box.size : 1

    AnimatedImage {
        id: img
        source: root.useFallback ? "file://" + root.fallback : root.path ? "file://" + root.path : ""
        cache: false; asynchronous: true; playing: root.playing
        onStatusChanged: if (status === Image.Error && !root.useFallback) root.missing = true
        fillMode: root.framed ? Image.Stretch : Image.PreserveAspectCrop
        x: root.framed ? -root.box.x * root.k : 0
        y: root.framed ? -root.box.y * root.k : 0
        width: root.framed ? root.box.w * root.k : root.width
        height: root.framed ? root.box.h * root.k : root.height
    }
}
