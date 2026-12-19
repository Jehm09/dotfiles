import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common

// Popover que cuelga de un elemento de la barra. Entra con la curva decel y sale con accel;
// un clic fuera lo cierra.
PopupWindow {
    id: root
    property Item anchorItem
    property bool open: false
    property bool centered: false
    // false: popup informativo (hover) que no toma el foco ni se cierra con clic afuera
    property bool grab: true
    property int padding: Theme.s(6)
    default property alias content: body.data
    // Contenido que se crea recién la primera vez que se abre (y se conserva): no ocupa memoria mientras
    // nunca se abrió. Ojo: el primer abrir lo arma antes de animar.
    property Component lazyContent: null
    property bool everOpened: false
    onOpenChanged: if (open) everOpened = true
    readonly property int shadow: Theme.s(16)

    anchor.item: anchorItem
    anchor.rect.x: !anchorItem ? 0 : centered ? (anchorItem.width - implicitWidth) / 2 : -shadow
    anchor.rect.y: anchorItem ? anchorItem.height + Theme.s(6) - shadow / 2 : 0
    implicitWidth: panel.width + shadow * 2
    implicitHeight: panel.height + shadow * 2
    visible: open || panel.opacity > 0
    color: "transparent"

    Rectangle {
        id: panel
        x: root.shadow
        y: root.shadow / 2
        width: body.implicitWidth + root.padding * 2
        height: body.implicitHeight + root.padding * 2
        radius: Theme.radiusCard
        color: Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, Math.min(1, Theme.panelOpacity + 0.02))
        border.width: Theme.s(1)
        border.color: Theme.line
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : 0.97
        transformOrigin: root.centered ? Item.Top : Item.TopLeft
        transform: Translate { y: root.open ? 0 : -Theme.s(6); Behavior on y { Anim { duration: root.open ? 320 : 180 } } }
        Behavior on opacity { Anim { duration: root.open ? 220 : 180; easing.bezierCurve: root.open ? Theme.curveDecel : Theme.curveAccel } }
        Behavior on scale { Anim { duration: root.open ? 320 : 180; easing.bezierCurve: root.open ? Theme.curveDecel : Theme.curveAccel } }

        Item {
            id: body
            x: root.padding
            y: root.padding
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
            Loader { active: root.lazyContent !== null && root.everOpened; sourceComponent: root.lazyContent }
        }
    }

    HyprlandFocusGrab {
        windows: [root]
        active: root.open && root.grab
        onCleared: root.open = false
    }
}
