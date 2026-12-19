pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Desplegable: muestra la opción elegida y al hacer clic abre la lista encima de la página.
// options: [{ value, label, icon? }] o lista de strings.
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
    border.color: list.visible ? Theme.primary : Theme.line

    Row {
        id: row
        x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.s(8)
        Icon { visible: text !== ""; text: root.current?.icon ?? root.icon; size: Theme.s(16); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
        Label { text: root.current?.label ?? "—"; font.family: root.current?.font ?? Theme.font; font.pixelSize: Theme.s(12.5); color: Theme.text; anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.width - Theme.s(64)) }
    }
    Icon { anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: "expand_more"; size: Theme.s(18); color: Theme.textDim
        rotation: list.visible ? 180 : 0; Behavior on rotation { Anim { duration: 200 } } }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.visible ? list.close() : list.open() }

    // La lista vive en la raíz de la ventana para quedar encima de todo; un clic afuera la cierra
    Item {
        id: list
        parent: root.Window.contentItem
        anchors.fill: parent
        visible: false
        z: 1000
        function open() {
            const p = root.mapToItem(parent, 0, 0);
            const h = Math.min(menu.implicitHeight, Theme.s(380), parent.height - Theme.s(16));
            menu.x = Math.min(p.x, parent.width - menu.width - Theme.s(8));
            menu.y = p.y + root.height + h + Theme.s(4) < parent.height ? p.y + root.height + Theme.s(4) : p.y - h - Theme.s(4);
            visible = true;
        }
        function close() { visible = false; }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: list.close(); onWheel: list.close() }
        Rectangle {
            id: menu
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
                        Row {
                            x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.s(8)
                            Icon { visible: !!opt.modelData.icon; text: opt.modelData.icon ?? ""; size: Theme.s(16); color: opt.selected ? Theme.primary : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: opt.modelData.label; font.family: opt.modelData.font ?? Theme.font; font.pixelSize: Theme.s(12.5); color: opt.selected ? Theme.textHi : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Icon { visible: opt.selected; anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: "check"; size: Theme.s(16); color: Theme.primary }
                        MouseArea { id: oh; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { list.close(); root.picked(opt.modelData.value); } }
                    }
                }
            }
        }
    }
}
