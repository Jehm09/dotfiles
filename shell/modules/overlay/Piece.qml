import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Something on screen: a loose piece or a pinned panel. With the bar open it's dragged (it snaps to the edges and the
// center), resized from its corner and, once clicked, shows its buttons. It lives directly in Overlay's canvas.
Item {
    id: root
    required property string widget
    readonly property Item canvas: parent
    readonly property var info: OverlayState.info(widget)
    readonly property var st: OverlayState.entry(widget)
    readonly property bool loose: info.loose ?? false
    readonly property bool editing: canvas?.editing ?? false
    readonly property bool selected: editing && canvas.selected === widget
    readonly property bool clickthrough: loose || st.clickthrough
    readonly property bool resizable: !loose || widget === "floatingImage"
    readonly property real pad: loose ? 0 : Theme.s(14)
    readonly property real margin: Theme.s(20)
    readonly property real cardWidth: Math.max(Theme.s(320), Math.min(Theme.s(640), (st.width > 0 ? st.width : Theme.s(340)) + growth))

    // While dragging or resizing
    property bool moving: false
    property point dragged
    property real growth: 0

    width: loose ? content.implicitWidth : cardWidth
    height: content.implicitHeight + pad * 2
    readonly property real homeX: st.px >= 0 ? st.px : margin + st.fx * (canvas.width - margin * 2 - width)
    readonly property real homeY: st.py >= 0 ? st.py : margin + st.fy * (canvas.height - margin * 2 - height)
    x: Math.round(Math.max(0, Math.min(canvas.width - width, moving ? dragged.x : homeX)))
    y: Math.round(Math.max(0, Math.min(canvas.height - height, moving ? dragged.y : homeY)))
    z: selected ? 1 : 0
    opacity: editing || loose || !clickthrough ? 1 : Config.options.overlay.clickthroughOpacity
    Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }

    function center() { OverlayState.update(widget, { px: Math.round((canvas.width - width) / 2), py: Math.round((canvas.height - height) / 2) }); }
    Connections {
        target: OverlayState
        function onRequestCenter(id) { if (id === root.widget) root.center(); }
    }

    // Pinned and not "click through": takes clicks even with the bar closed
    readonly property bool takesClicks: st.pinned && !clickthrough
    onTakesClicksChanged: OverlayState.setClickable(root, takesClicks)
    Component.onCompleted: OverlayState.setClickable(root, takesClicks)
    Component.onDestruction: OverlayState.setClickable(root, false)

    Rectangle {
        visible: !root.loose
        anchors.fill: parent
        radius: Theme.radiusWindow
        color: Theme.layer1
        border.width: 1
        border.color: Theme.line
    }

    // Below the content: its buttons and sliders keep their clicks
    MouseArea {
        id: drag
        enabled: root.editing
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point start
        property point from
        // Snaps `v` to the start margin, the center or the end margin; `guide` is where the line is drawn
        function snap(v, size, total) {
            const near = Theme.s(12);
            for (const [at, guide] of [[root.margin, root.margin], [(total - size) / 2, total / 2], [total - root.margin - size, total - root.margin]])
                if (Math.abs(v - at) < near) return { at: at, guide: guide };
            return { at: v, guide: -1 };
        }
        onPressed: m => { root.canvas.selected = root.widget; start = mapToItem(root.canvas, m.x, m.y); from = Qt.point(root.x, root.y); }
        onPositionChanged: m => {
            if (!pressed) return;
            const p = mapToItem(root.canvas, m.x, m.y), dx = p.x - start.x, dy = p.y - start.y;
            if (!root.moving && Math.hypot(dx, dy) < Theme.s(3)) return;
            const h = snap(from.x + dx, root.width, root.canvas.width), v = snap(from.y + dy, root.height, root.canvas.height);
            root.dragged = Qt.point(h.at, v.at);
            root.moving = true;
            root.canvas.guideX = h.guide;
            root.canvas.guideY = v.guide;
        }
        function finish() {
            if (root.moving) OverlayState.update(root.widget, { px: root.x, py: root.y });
            root.moving = false;
            root.canvas.guideX = -1;
            root.canvas.guideY = -1;
        }
        onReleased: finish()
        onCanceled: finish()
        onWheel: w => {
            if (root.widget !== "floatingImage") { w.accepted = false; return; }
            root.setImageScale(Config.options.overlay.imageScale + (w.angleDelta.y > 0 ? 0.05 : -0.05));
        }
    }
    function setImageScale(v) { Config.options.overlay.imageScale = Math.round(Math.max(0.1, Math.min(5, v)) * 100) / 100; }

    PanelContent {
        id: content
        x: root.pad; y: root.pad
        // Loose pieces have their own size; panels follow the card
        Binding on width { when: !root.loose; value: root.cardWidth - root.pad * 2 }
        panel: root.widget
        inPiece: true
    }

    Rectangle {
        visible: root.editing && (root.selected || drag.containsMouse)
        anchors { fill: parent; margins: -Theme.s(4) }
        radius: Theme.radiusWindow
        color: "transparent"
        border.width: root.selected ? 2 : 1
        border.color: Theme.primary
    }

    // Resize corner
    Rectangle {
        visible: root.selected && root.resizable
        anchors { horizontalCenter: parent.right; verticalCenter: parent.bottom }
        width: Theme.s(14); height: width; radius: width / 2
        color: Theme.primary
        MouseArea {
            anchors { fill: parent; margins: -Theme.s(6) }
            cursorShape: Qt.SizeFDiagCursor
            property real startX
            property real startScale
            onPressed: m => { startX = mapToItem(root.canvas, m.x, m.y).x; startScale = Config.options.overlay.imageScale;
                // The opposite corner stays put
                OverlayState.update(root.widget, { px: root.x, py: root.y }); }
            onPositionChanged: m => {
                const dx = mapToItem(root.canvas, m.x, m.y).x - startX, natural = content.item?.naturalWidth ?? 0;
                if (!root.loose) root.growth = dx;
                else if (natural > 0) root.setImageScale(startScale + dx / natural);
            }
            onReleased: { if (!root.loose) { OverlayState.update(root.widget, { width: Math.round(root.cardWidth) }); root.growth = 0; } }
        }
    }

    // Buttons of the selected piece, above it or below if they don't fit
    Rectangle {
        id: tools
        visible: root.selected && !root.moving
        width: toolRow.implicitWidth + Theme.s(8); height: toolRow.implicitHeight + Theme.s(8)
        x: Math.round(Math.max(Theme.s(8) - root.x, Math.min(root.canvas.width - root.x - width - Theme.s(8), (root.width - width) / 2)))
        y: root.y > height + Theme.s(16) ? -height - Theme.s(12) : root.height + Theme.s(12)
        radius: Theme.radiusCard
        color: Theme.layer1
        border.width: 1; border.color: Theme.line
        MouseArea { anchors.fill: parent }
        Row {
            id: toolRow
            anchors.centerIn: parent
            spacing: Theme.s(2)
            BarButton { tooltip: "Center"; onClicked: root.center()
                Icon { anchors.verticalCenter: parent.verticalCenter; text: "recenter" } }
            BarButton { visible: root.loose; tooltip: root.st.pinned ? "Stays while you play" : "Only while the bar is open"
                onClicked: OverlayState.togglePinned(root.widget)
                Icon { anchors.verticalCenter: parent.verticalCenter; text: "keep"; fill: root.st.pinned; color: root.st.pinned ? Theme.primary : Theme.text } }
            BarButton { visible: !root.loose; tooltip: root.st.clickthrough ? "Clicks go through to the game" : "Takes clicks while you play"
                onClicked: OverlayState.update(root.widget, { clickthrough: !root.st.clickthrough })
                Icon { anchors.verticalCenter: parent.verticalCenter; text: "mouse"; fill: !root.st.clickthrough; color: root.st.clickthrough ? Theme.text : Theme.primary } }
            BarButton { tooltip: "Remove"; onClicked: OverlayState.remove(root.widget)
                Icon { anchors.verticalCenter: parent.verticalCenter; text: "close" } }
        }
    }
}
