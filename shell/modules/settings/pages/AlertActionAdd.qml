pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// "+" de una fila de Temperature alerts: abre encima de la página la lista de acciones que faltan; un clic
// afuera la cierra. Archivo aparte: como componente inline, la recarga en caliente del shell no lo reconocía.
BarButton {
    id: add
    property var missing: []
    property var info: ({})       // acción → [ícono, nombre, peligrosa]
    signal chosen(string action)
    visible: missing.length > 0
    implicitWidth: Theme.s(28); implicitHeight: Theme.s(24); radius: height / 2
    baseColor: menuBox.shown ? Theme.layer3 : "transparent"; border.width: 1; border.color: menuBox.shown ? Theme.primary : Theme.outline
    tooltip: menuBox.shown ? "" : "Add an action"
    onClicked: menuBox.shown ? menuBox.shown = false : menuBox.open()
    Icon { text: "add"; size: Theme.s(15); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
    Item {
        id: menuBox
        parent: add.Window.contentItem
        anchors.fill: parent
        z: 1000
        property bool shown: false
        visible: shown || addMenu.opacity > 0
        function open() {
            const p = add.mapToItem(parent, 0, 0);
            addMenu.x = Math.min(p.x, parent.width - addMenu.width - Theme.s(8));
            addMenu.baseY = p.y + add.height + addMenu.height + Theme.s(8) < parent.height ? p.y + add.height + Theme.s(4) : p.y - addMenu.height - Theme.s(4);
            shown = true;
        }
        MouseArea { anchors.fill: parent; enabled: menuBox.shown; acceptedButtons: Qt.AllButtons; onPressed: menuBox.shown = false; onWheel: menuBox.shown = false }
        Rectangle {
            id: addMenu
            property real baseY: 0
            y: baseY + (menuBox.shown ? 0 : -Theme.s(6))
            opacity: menuBox.shown ? 1 : 0
            Behavior on y { Anim { duration: menuBox.shown ? 240 : 140 } }
            Behavior on opacity { NumberAnimation { duration: menuBox.shown ? 160 : 120 } }
            width: Theme.s(220); height: addCol.implicitHeight + Theme.s(8)
            radius: Theme.radiusControl
            color: Theme.layer2; border.width: 1; border.color: Theme.line
            Column {
                id: addCol
                x: Theme.s(4); y: Theme.s(4); width: parent.width - Theme.s(8)
                Repeater {
                    model: add.missing
                    Rectangle {
                        id: addOpt
                        required property string modelData
                        readonly property var info: add.info[modelData] ?? ["add", modelData, false]
                        width: addCol.width; height: Theme.s(32); radius: Theme.radiusSmall
                        color: addArea.containsMouse ? Theme.layer4 : "transparent"
                        Row {
                            x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(8)
                            Icon { text: addOpt.info[0]; size: Theme.s(16); color: addOpt.info[2] ? Theme.error : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: addOpt.info[1]; font.pixelSize: Theme.s(12.5); color: addOpt.info[2] ? Theme.error : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { id: addArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { menuBox.shown = false; add.chosen(addOpt.modelData); } }
                    }
                }
            }
        }
    }
}
