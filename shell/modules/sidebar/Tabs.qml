import QtQuick
import qs.common
import qs.common.widgets

// Pestañas con subrayado que se desliza.
Item {
    id: root
    property var tabs: []          // [{ icon, text, badge }]
    property int current: 0
    implicitHeight: Theme.s(38)

    Row {
        id: row
        anchors.fill: parent
        Repeater {
            id: rep
            model: root.tabs
            delegate: Item {
                required property var modelData
                required property int index
                width: row.width / root.tabs.length
                height: row.height
                Row {
                    anchors.centerIn: parent
                    spacing: Theme.s(6)
                    Icon { text: modelData.icon; size: Theme.s(16); color: index === root.current ? Theme.textHi : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: modelData.text; color: index === root.current ? Theme.textHi : Theme.textDim; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        visible: (modelData.badge ?? 0) > 0
                        width: badge.implicitWidth + Theme.s(10); height: Theme.s(16); radius: Theme.s(4)
                        color: Theme.layer4; anchors.verticalCenter: parent.verticalCenter
                        Label { id: badge; anchors.centerIn: parent; text: modelData.badge ?? ""; font.pixelSize: Theme.s(11) }
                    }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.current = index }
            }
        }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
    Rectangle {
        readonly property real tabW: root.width / Math.max(1, root.tabs.length)
        anchors.bottom: parent.bottom
        x: tabW * root.current + Theme.s(18)
        width: tabW - Theme.s(36)
        height: Theme.s(2); radius: 1
        color: Theme.primary
        Behavior on x { Anim { duration: 300 } }
    }
}
