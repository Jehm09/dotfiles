import QtQuick
import Quickshell
import qs.common

// Etiqueta flotante sobre el elemento donde se declara. Se dibuja en la raíz de la ventana para que
// ningún `clip` de los contenedores la corte (panel del sidebar, tarjeta de abajo), y se corre para
// quedar entera dentro de la ventana; si no entra arriba, va debajo.
// Se destruye junto con el elemento donde se declaró (ese sigue siendo su dueño, aunque se dibuje afuera).
// En la barra (su ventana tiene `tooltipBelow`) va en un popup aparte, debajo de la barra: adentro no hay lugar.
Rectangle {
    id: root
    property alias text: label.text
    property bool shown: true
    // Elemento al que acompaña: el padre visual donde se declaró
    property Item anchorItem: null
    readonly property bool active: shown && !!anchorItem && anchorItem.visible
    readonly property var hostWindow: anchorItem?.QsWindow.window ?? null
    readonly property bool popup: (hostWindow?.tooltipBelow ?? -1) >= 0
    property real popupY: 0
    opacity: active && !popup ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 120 } }
    width: label.implicitWidth + Theme.s(12)
    height: Math.max(Theme.s(22), label.implicitHeight + Theme.s(8))
    radius: Theme.radiusSmall
    color: Theme.layer4
    z: 1000

    function place() {
        if (!anchorItem) anchorItem = parent;
        if (popup) { popupY = hostWindow.tooltipBelow - anchorItem.mapToItem(null, 0, 0).y + Theme.s(6); return; }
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

    LazyLoader {
        active: root.popup && root.text !== ""
        PopupWindow {
            anchor.item: root.anchorItem
            anchor.rect.x: Math.round((root.anchorItem.width - implicitWidth) / 2)
            anchor.rect.y: Math.round(root.popupY)
            implicitWidth: bubble.width
            implicitHeight: bubble.height
            color: "transparent"
            visible: bubble.opacity > 0
            Rectangle {
                id: bubble
                width: root.width; height: root.height; radius: root.radius
                color: root.color
                opacity: root.active ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                Label { anchors.centerIn: parent; text: root.text; font.pixelSize: Theme.s(11); color: Theme.textHi; horizontalAlignment: Text.AlignHCenter }
            }
        }
    }
}
