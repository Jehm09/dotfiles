import QtQuick
import qs.common

// Single-line text field, with placeholder text when empty.
Rectangle {
    id: root
    property alias text: input.text
    property alias input: input
    property string placeholder: ""
    property string icon: ""
    property bool error: false
    signal accepted()
    signal editingFinished()

    implicitWidth: Theme.s(220)
    implicitHeight: Theme.s(32)
    radius: Theme.radiusControl
    color: Theme.layer2
    border.width: 1
    border.color: root.error ? Theme.error : input.activeFocus ? Theme.primary : Theme.line
    Behavior on border.color { ColorAnim {} }

    Icon {
        id: lead
        visible: root.icon !== ""
        anchors { left: parent.left; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
        text: root.icon; size: Theme.s(17); color: Theme.textDim
    }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: root.icon !== "" ? Theme.s(18) + lead.width : Theme.s(10); rightMargin: Theme.s(10) }
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text
        selectionColor: Theme.primaryContainer
        selectedTextColor: Theme.textOnPrimaryContainer
        font.family: Theme.font
        font.pixelSize: Theme.s(12.5)
        clip: true
        selectByMouse: true
        onAccepted: root.accepted()
        onEditingFinished: root.editingFinished()
    }
    Label {
        anchors { fill: input }
        visible: input.text === "" && input.preeditText === ""
        text: root.placeholder
        color: root.error ? Theme.error : Theme.textDim
        font.pixelSize: Theme.s(12.5)
    }
}
