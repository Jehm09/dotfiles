pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Desplegable: muestra la opción elegida y al hacer clic abre la lista encima de la página.
// options: [{ value, label, icon?, image? (ícono de app), hint? (nota gris a la derecha) }] o lista de strings.
Rectangle {
    id: root
    property var options: []
    property var value
    property string icon: ""
    property real minWidth: Theme.s(180)
    signal picked(var value)

    readonly property var items: options.map(o => typeof o === "object" ? o : { value: o, label: String(o) })
    readonly property var current: items.find(i => i.value === value) ?? null
    implicitWidth: Math.max(minWidth, row.implicitWidth + Theme.s(40))
    implicitHeight: Theme.s(32)
    radius: Theme.radiusControl
    color: area.containsMouse ? Theme.layer3 : Theme.layer2
    border.width: 1
    border.color: list.shown ? Theme.primary : Theme.line
    Behavior on color { ColorAnim { duration: 150 } }
    Behavior on border.color { ColorAnim { duration: 150 } }

    Row {
        id: row
        x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.s(8)
        AppIcon { visible: !!root.current?.image; source: root.current?.image ?? ""; size: Theme.s(20); anchors.verticalCenter: parent.verticalCenter }
        Icon { visible: text !== "" && !root.current?.image; text: root.current?.icon ?? root.icon; size: Theme.s(16); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
        Label { text: root.current?.label ?? "—"; font.family: root.current?.font ?? Theme.font; font.pixelSize: Theme.s(12.5); color: Theme.text; anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.width - Theme.s(64)) }
    }
    Icon { anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: "expand_more"; size: Theme.s(18); color: Theme.textDim
        rotation: list.shown ? 180 : 0; Behavior on rotation { Anim { duration: 250 } } }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.shown ? list.close() : list.open() }

    // La lista vive en la raíz de la ventana para quedar encima de todo; un clic afuera la cierra
    Item {
        id: list
        parent: root.Window.contentItem
        anchors.fill: parent
        // shown = abierto; visible sigue hasta que termina el fundido de cierre
        property bool shown: false
        property bool above: false
        visible: shown || menu.opacity > 0
        z: 1000
        function open() {
            const p = root.mapToItem(parent, 0, 0);
            const h = Math.min(menu.implicitHeight, Theme.s(380), parent.height - Theme.s(16));
            menu.x = Math.min(p.x, parent.width - menu.width - Theme.s(8));
            above = p.y + root.height + h + Theme.s(4) >= parent.height;
            menu.baseY = above ? p.y - h - Theme.s(4) : p.y + root.height + Theme.s(4);
            shown = true;
        }
        function close() { shown = false; }
        MouseArea { anchors.fill: parent; enabled: list.shown; acceptedButtons: Qt.AllButtons; onPressed: list.close(); onWheel: list.close() }
        Rectangle {
            id: menu
            property real baseY: 0
            // Aparece deslizándose desde el campo (hacia abajo, o hacia arriba si se abre encima)
            y: baseY + (list.shown ? 0 : (list.above ? Theme.s(8) : -Theme.s(8)))
            opacity: list.shown ? 1 : 0
            scale: list.shown ? 1 : 0.97
            transformOrigin: list.above ? Item.Bottom : Item.Top
            Behavior on y { Anim { duration: list.shown ? 260 : 160 } }
            Behavior on opacity { NumberAnimation { duration: list.shown ? 180 : 140 } }
            Behavior on scale { Anim { duration: list.shown ? 260 : 160 } }
            width: Math.max(root.width, Theme.s(200))
            readonly property real rowH: Theme.s(32)
            implicitHeight: root.items.length * rowH + Theme.s(8)
            height: Math.min(implicitHeight, Theme.s(380), list.height - Theme.s(16))
            radius: Theme.radiusControl
            color: Theme.layer2
            border.width: 1; border.color: Theme.line
            clip: true
            // Las opciones se crean solo con la lista abierta y solo las visibles (p. ej. cientos de fuentes)
            Loader {
                anchors { fill: parent; margins: Theme.s(4) }
                active: list.visible
                sourceComponent: ListView {
                    id: optList
                    model: root.items
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: root.items.findIndex(i => i.value === root.value)
                    Component.onCompleted: positionViewAtIndex(Math.max(0, currentIndex), ListView.Center)
                    delegate: Rectangle {
                        id: opt
                        required property var modelData
                        readonly property bool selected: modelData.value === root.value
                        width: optList.width; height: menu.rowH
                        radius: Theme.radiusSmall
                        color: oh.containsMouse ? Theme.layer4 : selected ? Theme.layer3 : "transparent"
                        Behavior on color { ColorAnim { duration: 120 } }
                        Row {
                            x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.s(8)
                            AppIcon { visible: !!opt.modelData.image; source: opt.modelData.image ?? ""; size: Theme.s(18); anchors.verticalCenter: parent.verticalCenter }
                            Icon { visible: !!opt.modelData.icon && !opt.modelData.image; text: opt.modelData.icon ?? ""; size: Theme.s(16); color: opt.selected ? Theme.primary : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: opt.modelData.label; font.family: opt.modelData.font ?? Theme.font; font.pixelSize: Theme.s(12.5); color: opt.selected ? Theme.textHi : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Icon { visible: opt.selected; anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: "check"; size: Theme.s(16); color: Theme.primary }
                        Label { visible: !opt.selected && !!opt.modelData.hint; anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                            text: opt.modelData.hint ?? ""; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                        MouseArea { id: oh; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { list.close(); root.picked(opt.modelData.value); } }
                    }
                }
            }
        }
    }
}
