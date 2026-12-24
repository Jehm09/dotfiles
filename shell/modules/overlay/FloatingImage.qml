import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// A loose image or GIF on screen (a link or a file, in Settings → Interface → Overlay).
// The mouse wheel makes it bigger or smaller.
OverlayWidget {
    id: root
    widgetId: "floatingImage"
    resizable: false
    showClickable: false
    forceClickthrough: true
    fadeWhenClickthrough: false
    // Empty = the repo's default image
    readonly property string source: Config.options.overlay.image || Paths.defaultGif
    readonly property real zoom: Config.options.overlay.imageScale
    minWidth: image.status === AnimatedImage.Ready ? Math.max(Theme.s(60), image.implicitWidth * zoom) : Theme.s(240)
    minHeight: image.status === AnimatedImage.Ready ? Math.max(Theme.s(60), image.implicitHeight * zoom) : Theme.s(80)

    AnimatedImage {
        id: image
        anchors.centerIn: parent
        width: implicitWidth * root.zoom
        height: implicitHeight * root.zoom
        source: !root.source ? "" : root.source.startsWith("/") ? "file://" + root.source : root.source
        playing: root.visible
        asynchronous: true
        cache: false      // see DesktopImages: with cache a long GIF keeps all its frames in RAM
        smooth: true
        mipmap: true
    }
    Label {
        visible: image.status !== AnimatedImage.Ready
        anchors.centerIn: parent
        width: parent.width - Theme.s(16)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        text: image.status === AnimatedImage.Error ? "Couldn't load the image" : "Loading…"
        color: Theme.textDim
    }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: e => Config.options.overlay.imageScale = Math.max(0.1, Math.min(5, root.zoom + (e.angleDelta.y > 0 ? 0.1 : -0.1)))
    }
}
