pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Selector de opciones en línea. options: [{ value, label, icon?, hint? }] o lista de strings (hint: atajo, p. ej. "1").
Rectangle {
    id: root
    property var options: []
    property var value
    property bool fill: false     // opciones del mismo ancho, ocupando todo el ancho dado
    signal picked(var value)

    readonly property var items: options.map(o => typeof o === "object" ? o : { value: o, label: o })
    implicitWidth: row.implicitWidth + Theme.s(4)
    implicitHeight: Theme.s(30)
    radius: Theme.radiusControl
    color: Theme.layer2
    border.width: 1
    border.color: Theme.line

    Rectangle {
        id: knob
        // rep.count: re-evaluar cuando ya existen los delegados (itemAt no avisa)
        readonly property Item target: rep.count, rep.itemAt(root.items.findIndex(i => i.value === root.value))
        visible: !!target
        x: target ? row.x + target.x : 0
        width: target ? target.width : 0
        y: Theme.s(2); height: parent.height - Theme.s(4)
        radius: Theme.radiusSmall
        color: Theme.layer4
        border.width: 1; border.color: Theme.line
        Behavior on x { Anim { duration: 250 } }
        Behavior on width { Anim { duration: 250 } }
    }
    Row {
        id: row
        x: Theme.s(2); height: parent.height
        Repeater {
            id: rep
            model: root.items
            delegate: Item {
                id: opt
                required property var modelData
                readonly property bool selected: modelData.value === root.value
                width: root.fill ? (root.width - Theme.s(4)) / root.items.length : content.implicitWidth + Theme.s(22)
                height: row.height
                Row {
                    id: content
                    anchors.centerIn: parent
                    spacing: Theme.s(5)
                    Icon { visible: !!opt.modelData.icon; text: opt.modelData.icon ?? ""; size: Theme.s(15); color: opt.selected ? Theme.primary : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: opt.modelData.label; font.pixelSize: Theme.s(12.5); font.weight: opt.selected ? Font.DemiBold : Font.Normal; color: opt.selected ? Theme.textHi : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    Label { visible: !!opt.modelData.hint; text: opt.modelData.hint ?? ""; font.family: Theme.fontMono; font.pixelSize: Theme.s(10); color: Theme.outline; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.picked(opt.modelData.value) }
            }
        }
    }
}
