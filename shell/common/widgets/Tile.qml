import QtQuick
import qs.common

// Sidebar quick button. With `label` it shows text; with `hasMenu` it splits in two: the body
// toggles and the arrow opens the details.
Item {
    id: root
    property string icon
    property string label
    property string status
    property bool on: false
    property bool hasMenu: false
    property bool busy: false
    property bool round: false
    property string tooltip: ""
    signal toggled()
    // Flecha o clic derecho
    signal menuRequested()

    implicitHeight: Theme.s(48)

    component Part: Rectangle {
        id: part
        property bool hovered: area.containsMouse
        property alias pressed: area.pressed
        signal clicked()
        signal rightClicked()
        color: root.on ? Theme.primary : Theme.layer3
        Behavior on color { ColorAnim {} }
        Rectangle { anchors.fill: parent; radius: parent.radius; color: root.on ? Theme.textOnPrimary : Theme.text; opacity: area.pressed ? 0.12 : area.containsMouse ? 0.07 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } } }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => m.button === Qt.RightButton ? part.rightClicked() : part.clicked() }
    }

    Part {
        id: body
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: root.hasMenu ? arrow.left : parent.right; rightMargin: root.hasMenu ? Theme.s(2) : 0 }
        radius: root.round ? height / 2 : Theme.radiusCard
        topRightRadius: root.hasMenu ? Theme.s(4) : radius
        bottomRightRadius: root.hasMenu ? Theme.s(4) : radius
        onClicked: root.toggled()
        onRightClicked: root.menuRequested()

        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: root.label ? Theme.s(11) : (parent.width - width) / 2
            spacing: Theme.s(9)
            Icon {
                visible: !root.busy
                text: root.icon; size: Theme.s(19); fill: root.on
                color: root.on ? Theme.textOnPrimary : Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
            Spinner {
                visible: root.busy
                size: Theme.s(19)
                color: root.on ? Theme.textOnPrimary : Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }
            Column {
                visible: root.label !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: body.width - Theme.s(48)
                Label { text: root.label; width: parent.width; color: root.on ? Theme.textOnPrimary : Theme.text; font.weight: Font.Medium; font.pixelSize: Theme.s(12.5) }
                Label { visible: text !== ""; text: root.status; width: parent.width; color: root.on ? Theme.textOnPrimary : Theme.textDim; opacity: 0.8; font.pixelSize: Theme.s(11) }
            }
        }
    }
    Part {
        id: arrow
        visible: root.hasMenu
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: root.hasMenu ? Theme.s(34) : 0
        radius: Theme.radiusCard
        topLeftRadius: Theme.s(4)
        bottomLeftRadius: Theme.s(4)
        onClicked: root.menuRequested()
        onRightClicked: root.menuRequested()
        Icon {
            anchors.centerIn: parent; text: "chevron_right"; size: Theme.s(18)
            color: root.on ? Theme.textOnPrimary : Theme.text
            anchors.horizontalCenterOffset: arrow.hovered ? Theme.s(2) : 0
            Behavior on anchors.horizontalCenterOffset { Anim { duration: 200 } }
        }
    }
    ToolTipLabel { text: root.tooltip; shown: root.tooltip !== "" && body.hovered }
}
