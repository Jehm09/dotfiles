import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Title of a game bar panel, its extra controls and the pin that leaves the panel on screen.
Item {
    id: root
    property string panel: ""       // "" = can't be pinned
    property string title: ""
    property bool inPiece: false    // already on screen: the piece has its own buttons
    default property alias extra: extras.data
    readonly property bool pinned: panel !== "" && OverlayState.isOn(panel)
    width: parent?.width ?? 0
    implicitHeight: Theme.s(30)

    Label {
        anchors { left: parent.left; right: extras.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
        text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(13.5); font.weight: Font.DemiBold
    }
    Row {
        id: extras
        anchors { right: pin.left; rightMargin: pin.visible ? Theme.s(4) : 0; verticalCenter: parent.verticalCenter }
        spacing: Theme.s(4)
    }
    BarButton {
        id: pin
        visible: root.panel !== "" && !root.inPiece
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        width: visible ? implicitWidth : 0
        tooltip: root.pinned ? "Remove from the screen" : "Pin: stays on screen"
        onClicked: OverlayState.toggle(root.panel)
        Icon { anchors.verticalCenter: parent.verticalCenter; text: "keep"; fill: root.pinned; color: root.pinned ? Theme.primary : Theme.textDim }
    }
}
