pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Frame of an overlay widget. The title bar (center, clicks, pin, close) only shows with the
// overlay open; drag by it and resize from the bottom right corner. Position and
// size are saved in OverlayState.
Item {
    id: root
    required property string widgetId
    default property alias content: body.data
    property bool framed: true                 // background and border (the crosshair has none)
    property bool resizable: true
    property bool showClickable: true          // "takes clicks when pinned" button
    property bool showCenter: false
    property bool fadeWhenClickthrough: true
    property bool forceClickthrough: false
    property real minWidth: Theme.s(240)
    property real minHeight: Theme.s(120)
    property real defaultWidth: minWidth
    property real defaultHeight: minHeight

    readonly property var info: OverlayState.info(widgetId)
    readonly property var st: OverlayState.entry(widgetId)
    // Open on this monitor (on another, only the pinned ones show here)
    readonly property bool overlayOpen: parent?.editing ?? false
    readonly property bool pinned: st.pinned
    readonly property bool clickthrough: forceClickthrough || st.clickthrough
    readonly property real pad: Theme.s(6)
    readonly property Item bodyItem: body

    // While dragging or resizing: how much it moved over the saved value
    property real dx: 0
    property real dy: 0
    property real dw: 0
    property real dh: 0
    // Those not resized by hand follow their content's size. The base size shrinks proportionally
    // on monitors shorter than OverlayState.baseHeight (it never grows); a saved size is kept as is
    readonly property real sizeK: st.baseSize ? Math.min(1, (parent?.height ?? OverlayState.baseHeight) / OverlayState.baseHeight) : 1
    readonly property real bodyW: Math.max(minWidth, (resizable && st.width > 0 ? st.width * sizeK : defaultWidth) + dw)
    readonly property real bodyH: Math.max(minHeight, (resizable && st.height > 0 ? st.height * sizeK : defaultHeight) + dh)
    width: bodyW + pad * 2
    height: titleBar.height + bodyH + pad

    // Without a saved position, the content is centered at the monitor fraction from OverlayState.defaults
    readonly property real baseX: st.x >= 0 ? st.x : parent.width * st.fx - width / 2
    readonly property real baseY: st.y >= 0 ? st.y : stackedY
    // Short screens: minimum sizes don't let them shrink all the way and the defaults could overlap. A widget at its
    // default position moves down below the earlier defaults (OverlayState.defaults order) if they overlap
    // horizontally; it only looks at earlier ones, so there are no cycles between their positions
    readonly property int order: Object.keys(OverlayState.defaults).indexOf(widgetId)
    readonly property real stackedY: {
        let top = parent.height * st.fy - titleBar.height - bodyH / 2;
        const before = Array.from(parent?.children ?? []).filter(o => o !== root && o.order !== undefined && o.order >= 0
            && o.order < order && o.visible && o.st.y < 0).sort((a, b) => a.order - b.order);
        for (const o of before) {
            const crossX = o.x < x + width && x < o.x + o.width;
            if (crossX && o.y <= top && o.y + o.height + Theme.s(8) > top) top = o.y + o.height + Theme.s(8);
        }
        return top;
    }
    x: Math.round(Math.max(0, Math.min(parent.width - width, baseX + dx)))
    y: Math.round(Math.max(0, Math.min(parent.height - height, baseY + dy)))

    visible: overlayOpen || pinned
    opacity: overlayOpen || !clickthrough || !fadeWhenClickthrough ? 1 : Config.options.overlay.clickthroughOpacity
    Behavior on opacity { NumberAnimation { duration: 200 } }

    function save() {
        OverlayState.update(widgetId, resizable ? { x: x, y: y, width: Math.round(bodyW), height: Math.round(bodyH) } : { x: x, y: y });
        dx = 0; dy = 0; dw = 0; dh = 0;
    }
    function center() {
        OverlayState.update(widgetId, { x: Math.round((parent.width - width) / 2), y: Math.round(parent.height / 2 - titleBar.height - bodyH / 2) });
    }
    Connections {
        target: OverlayState
        function onRequestCenter(id) { if (id === root.widgetId) root.center(); }
    }

    // Pinned and not "click through": takes clicks even with the overlay closed
    readonly property bool takesClicks: pinned && !clickthrough
    onTakesClicksChanged: OverlayState.setClickable(body, takesClicks)
    Component.onCompleted: OverlayState.setClickable(body, takesClicks)
    Component.onDestruction: OverlayState.setClickable(body, false)

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusWindow
        color: root.framed && root.overlayOpen ? Theme.layer1 : "transparent"
        border.width: root.overlayOpen ? 1 : 0
        border.color: Theme.line
        // So clicks on the widget don't reach the background (which closes the overlay)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }

    // Drags measuring in window coordinates: the widget itself moves under the mouse
    component DragArea: MouseArea {
        id: area
        property point start
        signal dragged(real x, real y)
        onPressed: m => area.start = area.mapToItem(null, m.x, m.y)
        onPositionChanged: m => { const p = area.mapToItem(null, m.x, m.y); area.dragged(p.x - area.start.x, p.y - area.start.y); }
    }

    Item {
        id: titleBar
        width: parent.width
        height: Theme.s(40)
        opacity: root.overlayOpen ? 1 : 0
        enabled: root.overlayOpen
        Behavior on opacity { NumberAnimation { duration: 150 } }

        DragArea {
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onDragged: (x, y) => { root.dx = x; root.dy = y; }
            onReleased: root.save()
        }
        Icon { id: titleIcon; x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter; text: root.info.icon; size: Theme.s(18); color: Theme.primary }
        Label {
            anchors { left: titleIcon.right; leftMargin: Theme.s(8); right: buttons.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
            text: root.info.title; color: Theme.textHi; font.weight: Font.Medium
        }
        Row {
            id: buttons
            anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
            spacing: Theme.s(2)
            BarButton { visible: root.showCenter; tooltip: "Center"; onClicked: root.center()
                Icon { text: "recenter"; size: Theme.s(17) } }
            BarButton { visible: root.showClickable && root.pinned; active: !root.clickthrough; tooltip: "Clickable when pinned"
                onClicked: OverlayState.update(root.widgetId, { clickthrough: !root.st.clickthrough })
                Icon { text: "mouse"; size: Theme.s(17); fill: !root.clickthrough } }
            BarButton { active: root.pinned; tooltip: "Pin: stays on screen with the overlay closed"
                onClicked: OverlayState.update(root.widgetId, { pinned: !root.pinned })
                Icon { text: "keep"; size: Theme.s(17); fill: root.pinned; color: root.pinned ? Theme.primary : Theme.text } }
            BarButton { tooltip: "Close"; onClicked: OverlayState.closeWidget(root.widgetId)
                Icon { text: "close"; size: Theme.s(17) } }
        }
    }

    Item {
        id: body
        x: root.pad
        y: titleBar.height
        width: root.bodyW
        height: root.bodyH
    }

    // Resize corner
    DragArea {
        visible: root.resizable && root.overlayOpen
        anchors { right: parent.right; bottom: parent.bottom }
        onDragged: (x, y) => { root.dw = x; root.dh = y; }
        onReleased: root.save()
        width: Theme.s(16); height: Theme.s(16)
        cursorShape: Qt.SizeFDiagCursor
        Icon { anchors.centerIn: parent; text: "drag_handle"; rotation: -45; size: Theme.s(13); color: Theme.textDim }
    }
}
