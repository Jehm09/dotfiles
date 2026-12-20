import QtQuick

// La imagen del AIO tal como se ve en la pantalla redonda: el encuadre elegido (crop { x, y, size, w, h } en
// píxeles de la imagen) o, sin encuadre, el centro. Va dentro de un ClippingRectangle redondo.
// fallback/fallbackCrop: lo que se muestra si `path` no carga (p. ej. todavía no hay copia de lo que está en la pantalla).
Item {
    id: root
    property string path
    property var crop: ({})
    property bool playing: true
    property string fallback
    property var fallbackCrop: ({})
    // Se marca una vez: con el respaldo cargado el estado vuelve a Ready y no debe volver a probar `path`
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
