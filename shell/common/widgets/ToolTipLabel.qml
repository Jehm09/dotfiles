import QtQuick
import Quickshell
import qs.common

// Floating label over the item where it's declared. Drawn at the window root so no container
// `clip` cuts it (sidebar panel, bottom card), and shifted to stay fully inside the window;
// if it doesn't fit above, it goes below.
// Destroyed along with the item where it was declared (that one stays its owner, even if drawn outside).
// On the bar (its window has `tooltipBelow`) it goes in a separate popup below the bar: there's no room inside.
Rectangle {
    id: root
    property alias text: label.text
    property bool shown: true
    // Item it goes with: the visual parent where it was declared
    property Item anchorItem: null
    readonly property bool active: shown && !!anchorItem && anchorItem.visible
    readonly property var hostWindow: anchorItem?.QsWindow.window ?? null
    readonly property bool popup: (hostWindow?.tooltipBelow ?? -1) >= 0
    property real popupY: 0
    // Rail against the right edge (its window has `tooltipSide`, the x where it starts): beside the item, not over its neighbor
    readonly property real sideFrom: hostWindow?.tooltipSide ?? -1
    opacity: active && !popup ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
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
        if (sideFrom >= 0 && g.x >= sideFrom) {
            x = Math.round(sideFrom - width - m);
            y = Math.round(Math.max(m, Math.min(H - height - m, g.y + (anchorItem.height - height) / 2)));
            return;
        }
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
                Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
                Label { anchors.centerIn: parent; text: root.text; font.pixelSize: Theme.s(11); color: Theme.textHi; horizontalAlignment: Text.AlignHCenter }
            }
        }
    }
}
