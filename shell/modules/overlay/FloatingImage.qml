import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Una imagen o GIF suelto en pantalla (enlace o archivo, en Settings → Interface → Overlay).
// La rueda del mouse la agranda o achica.
OverlayWidget {
    id: root
    widgetId: "floatingImage"
    resizable: false
    showClickable: false
    forceClickthrough: true
    fadeWhenClickthrough: false
    // Vacío = la imagen por defecto del repo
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
        cache: false      // ver DesktopImages: con caché un GIF largo guarda todos sus cuadros en RAM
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
