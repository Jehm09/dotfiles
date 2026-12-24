import QtQuick
import qs.common
import "icons.js" as Icons

// Ícono de Material Symbols por nombre. Los que usa el shell se dibujan desde su forma (icons.js, generado por
// icons.py) como un SVG que Qt rasteriza al tamaño exacto en píxeles y comparte en caché entre íconos iguales:
// como texto, la fuente variable rellena muestra costuras donde se superponen sus contornos, pierde el relleno con
// QtRendering y se ve pálida dentro de capas; como Shape costaba ~0,14 MB por ícono (esto ~0,03). Se encaja en la
// grilla de píxeles de la ventana (lo que el texto hace solo), si no se ve borroso. Un nombre que no esté en la
// tabla, o vector: false, sale como texto.
Item {
    id: root
    property string text: ""
    property real size: Theme.s(17)
    property bool fill: false
    property bool vector: true
    property color color: Theme.text
    Behavior on color { ColorAnim { duration: 180 } }
    // El relleno se anima como el eje FILL de la fuente variable (como en end-4): crece desde el contorno
    property real fillLevel: fill ? 1 : 0
    Behavior on fillLevel { enabled: !Theme.reduceMotion; NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }

    readonly property var glyph: vector ? (Icons.glyphs[text] ?? null) : null
    readonly property int px: Math.round(size)
    // 1 em de ancho y el alto de línea de la fuente (1,2 em, en píxeles enteros), glifo centrado
    implicitWidth: px
    implicitHeight: Math.round(size * 1.2)

    // Posición del glifo encajada en píxeles enteros de la ventana
    property real glyphX: 0
    property real glyphY: 0
    function snap() {
        const gx = (width - px) / 2, gy = (height - px) / 2;
        if (!glyph || !visible) { glyphX = gx; glyphY = gy; return; }
        const p = mapToItem(null, gx, gy);
        glyphX = gx + Math.round(p.x) - p.x;
        glyphY = gy + Math.round(p.y) - p.y;
    }
    onXChanged: snap()
    onYChanged: snap()
    onWidthChanged: snap()
    onHeightChanged: snap()
    onPxChanged: snap()
    onVisibleChanged: snap()
    onWindowChanged: snap()
    onGlyphChanged: { cache.morph = null; snap(); }
    Component.onCompleted: snap()

    // Respaldo (nombre fuera de la tabla): solo se crea si hace falta
    Loader {
        active: root.glyph === null && root.text !== ""
        anchors.fill: parent
        sourceComponent: Text {
            text: root.text
            font.family: Theme.fontIcon
            font.pixelSize: root.size
            font.variableAxes: ({ "FILL": root.fillLevel, "wght": 400 + 100 * root.fillLevel, "opsz": 20 })
            color: root.color
            renderType: Text.NativeRendering
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
        }
    }
    // Forma a mitad de relleno: los números del glifo sin relleno llevados hacia el base casi relleno (icons.py los
    // deja con la misma secuencia de comandos), en pasos de 0,1 como end-4; en 1, el glifo relleno de la fuente
    // Caché en un objeto (no en una propiedad): escribirla mientras se calcula `svg` no lo vuelve a disparar
    readonly property var cache: ({ morph: null })    // [trozos entre números, números sin relleno, números casi relleno]
    function shapeAt(t) {
        if (t <= 0) return glyph[0];
        if (t >= 1) return glyph[1];
        if (!cache.morph) {
            const to = glyph[2] ?? glyph[1];
            cache.morph = [glyph[0].split(/-?\d+/), glyph[0].match(/-?\d+/g).map(Number), to.match(/-?\d+/g).map(Number)];
        }
        const [parts, a, b] = cache.morph;
        let d = parts[0];
        for (let i = 0; i < a.length; i++) d += Math.round(a[i] + (b[i] - a[i]) * t) + parts[i + 1];
        return d;
    }
    // SVG no entiende #aarrggbb: color en rgb() y la transparencia aparte
    readonly property string svg: glyph === null ? "" : "data:image/svg+xml;utf8," + encodeURIComponent(
        `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 960 960"><path fill="rgb(${Math.round(color.r * 255)},`
        + `${Math.round(color.g * 255)},${Math.round(color.b * 255)})" fill-opacity="${color.a}" `
        + `d="${shapeAt(Math.round(fillLevel * 10) / 10)}"/></svg>`)

    Image {
        visible: root.glyph !== null
        x: root.glyphX
        y: root.glyphY
        width: root.px
        height: root.px
        sourceSize: Qt.size(root.px, root.px)
        source: root.svg
        // Qt carga el SVG en segundo plano: sin esto, durante una animación el ícono quedaba en blanco cada cuadro
        retainWhileLoading: true
    }
}
