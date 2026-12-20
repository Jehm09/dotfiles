import QtQuick
import qs.common

// Campo de texto de una línea, con texto de ayuda cuando está vacío.
Rectangle {
    id: root
    property alias text: input.text
    property alias input: input
    property string placeholder: ""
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

    TextInput {
        id: input
        anchors { fill: parent; leftMargin: Theme.s(10); rightMargin: Theme.s(10) }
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
