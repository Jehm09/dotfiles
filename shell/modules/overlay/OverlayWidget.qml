pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Marco de un widget del overlay. La barra de título (centrar, clics, fijar, cerrar) solo se ve con el
// overlay abierto; se arrastra por ella y se agranda desde la esquina de abajo a la derecha. Posición y
// tamaño quedan guardados en OverlayState.
Item {
    id: root
    required property string widgetId
    default property alias content: body.data
    property bool framed: true                 // fondo y borde (la mira va sin nada)
    property bool resizable: true
    property bool showClickable: true          // botón "recibe clics cuando está fijado"
    property bool showCenter: false
    property bool fadeWhenClickthrough: true
    property bool forceClickthrough: false
    property real minWidth: Theme.s(240)
    property real minHeight: Theme.s(120)
    property real defaultWidth: minWidth
    property real defaultHeight: minHeight

    readonly property var info: OverlayState.info(widgetId)
    readonly property var st: OverlayState.entry(widgetId)
    // Abierto en este monitor (en otro, aquí solo se ven los fijados)
    readonly property bool overlayOpen: parent?.editing ?? false
    readonly property bool pinned: st.pinned
    readonly property bool clickthrough: forceClickthrough || st.clickthrough
    readonly property real pad: Theme.s(6)
    readonly property Item bodyItem: body

    // Mientras se arrastra o agranda: lo que se movió sobre lo guardado
    property real dx: 0
    property real dy: 0
    property real dw: 0
    property real dh: 0
    // Los que no se agrandan a mano siguen el tamaño de su contenido. El tamaño de la base se achica en proporción
    // en monitores de menos de OverlayState.baseHeight de alto (nunca se agranda); el guardado se respeta tal cual
    readonly property real sizeK: st.baseSize ? Math.min(1, (parent?.height ?? OverlayState.baseHeight) / OverlayState.baseHeight) : 1
    readonly property real bodyW: Math.max(minWidth, (resizable && st.width > 0 ? st.width * sizeK : defaultWidth) + dw)
    readonly property real bodyH: Math.max(minHeight, (resizable && st.height > 0 ? st.height * sizeK : defaultHeight) + dh)
    width: bodyW + pad * 2
    height: titleBar.height + bodyH + pad

    // Sin posición guardada, el contenido queda centrado en la fracción del monitor de OverlayState.defaults
    readonly property real baseX: st.x >= 0 ? st.x : parent.width * st.fx - width / 2
    readonly property real baseY: st.y >= 0 ? st.y : stackedY
    // Pantallas bajas: los mínimos de tamaño no dejan achicarlos del todo y la base se podía encimar. Un widget en la
    // posición de la base baja hasta quedar debajo de los de la base que van antes (orden de OverlayState.defaults)
    // si se cruzan en horizontal; solo mira a los anteriores, así no hay ciclos entre sus posiciones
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

    // Fijado y sin "clics a través": recibe clics aunque el overlay esté cerrado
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
        // Que los clics en el widget no lleguen al fondo (que cierra el overlay)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
    }

    // Arrastra midiendo en coordenadas de la ventana: el propio widget se mueve debajo del mouse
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

    // Esquina para agrandar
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
