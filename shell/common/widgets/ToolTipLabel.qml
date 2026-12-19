import QtQuick
import qs.common

// Etiqueta flotante sobre el elemento donde se declara. Se dibuja en la raíz de la ventana para que
// ningún `clip` de los contenedores la corte (panel del sidebar, tarjeta de abajo), y se corre para
// quedar entera dentro de la ventana; si no entra arriba, va debajo.
// Se destruye junto con el elemento donde se declaró (ese sigue siendo su dueño, aunque se dibuje afuera).
Rectangle {
    id: root
    property alias text: label.text
    property bool shown: true
    // Elemento al que acompaña: el padre visual donde se declaró
    property Item anchorItem: null
    opacity: shown && anchorItem && anchorItem.visible ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 120 } }
    width: label.implicitWidth + Theme.s(12)
    height: Math.max(Theme.s(22), label.implicitHeight + Theme.s(8))
    radius: Theme.radiusSmall
    color: Theme.layer4
    z: 1000

    function place() {
        if (!anchorItem) anchorItem = parent;
        const top = anchorItem?.Window.contentItem;
        if (!top) return;
        if (parent !== top) parent = top;
        const g = anchorItem.mapToItem(top, 0, 0), m = Theme.s(4);
        const W = top.width, H = top.height;
        x = Math.round(Math.max(m, Math.min(W - width - m, g.x + (anchorItem.width - width) / 2)));
        let gy = g.y - height - m;
        if (gy < m) gy = Math.min(H - height - m, g.y + anchorItem.height + m);
        y = Math.round(gy);
    }
    onShownChanged: if (shown) place()
    onWidthChanged: if (shown) place()
    Component.onCompleted: place()

    Label { id: label; anchors.centerIn: parent; font.pixelSize: Theme.s(11); color: Theme.textHi }
}
