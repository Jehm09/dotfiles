pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Tareas: escribir y Enter para agregar; clic en el círculo marca hecha; la X la borra.
Item {
    id: root

    Rectangle {
        id: field
        width: parent.width; height: Theme.s(34)
        radius: Theme.radiusControl
        color: Theme.layer1
        border.width: 1
        border.color: input.activeFocus ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.5) : Theme.line
        Icon { id: plus; x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; text: "add"; color: Theme.textDim; size: Theme.s(18) }
        TextInput {
            id: input
            anchors { left: plus.right; leftMargin: Theme.s(8); right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            color: Theme.textHi
            font.family: Theme.font
            font.pixelSize: Theme.s(13)
            clip: true
            onAccepted: { Todo.add(text); text = ""; }
        }
        Label { anchors { left: input.left; verticalCenter: parent.verticalCenter }
            visible: !input.text; text: "Add a task"; color: Theme.textDim }
    }

    ListView {
        id: list
        anchors { top: field.bottom; topMargin: Theme.s(6); left: parent.left; right: parent.right; bottom: footer.top }
        clip: true
        model: Todo.items
        spacing: Theme.s(2)
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            width: list.width; height: Theme.s(32)
            radius: Theme.radiusSmall
            color: hover.hovered ? Theme.layer3 : "transparent"
            HoverHandler { id: hover }
            Rectangle {
                id: check
                x: Theme.s(6); anchors.verticalCenter: parent.verticalCenter
                width: Theme.s(18); height: width; radius: width / 2
                color: row.modelData.done ? Theme.primary : "transparent"
                border.width: row.modelData.done ? 0 : Theme.s(2)
                border.color: Theme.outline
                Icon { anchors.centerIn: parent; visible: row.modelData.done; text: "check"; size: Theme.s(14); color: Theme.textOnPrimary }
                MouseArea { anchors.fill: parent; anchors.margins: -Theme.s(4); cursorShape: Qt.PointingHandCursor; onClicked: Todo.toggle(row.index) }
            }
            Label {
                anchors { left: check.right; leftMargin: Theme.s(10); right: del.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                text: row.modelData.text
                color: row.modelData.done ? Theme.textDim : Theme.text
                font.strikeout: row.modelData.done
            }
            BarButton {
                id: del
                anchors { right: parent.right; rightMargin: Theme.s(2); verticalCenter: parent.verticalCenter }
                implicitWidth: Theme.s(26); implicitHeight: Theme.s(26)
                opacity: hover.hovered ? 1 : 0
                Icon { text: "close"; size: Theme.s(16); color: Theme.textDim }
                onClicked: Todo.remove(row.index)
            }
        }
        Label {
            anchors.centerIn: parent
            visible: list.count === 0
            text: "Nothing to do"
            color: Theme.textDim
        }
    }

    Row {
        id: footer
        anchors { right: parent.right; bottom: parent.bottom }
        height: visible ? Theme.s(26) : 0
        visible: Todo.items.some(i => i.done)
        BarButton {
            implicitHeight: Theme.s(24); padding: Theme.s(8)
            Label { text: "Clear completed"; color: Theme.textDim; font.pixelSize: Theme.s(11) }
            onClicked: Todo.clearDone()
        }
    }
}
