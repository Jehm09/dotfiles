import QtQuick
import qs.common

// Quick button. `look`:
//   card    icon, name and state on a card: a click toggles, its arrow (or right click) opens the details
//   row     the same without the card: the circle toggles and the rest opens the details, if it has any
//   circle  the circle with its name below; right click opens the details
Rectangle {
    id: root
    property string icon
    property string label
    property string status
    property bool on: false
    property string look: "card"
    property bool hasMenu: false
    property bool busy: false
    signal toggled()
    signal menuRequested()

    readonly property bool card: look === "card"
    readonly property bool round: look === "circle"
    readonly property int pad: card ? Theme.s(9) : 0
    readonly property int circle: Theme.s(40)
    readonly property bool onArrow: card && hasMenu && area.containsMouse && area.mouseX > width - Theme.s(34)
    readonly property bool onText: look === "row" && hasMenu && area.containsMouse && area.mouseX > circle + Theme.s(4)
    implicitWidth: circle
    implicitHeight: circle + pad * 2 + (round ? Theme.s(34) : 0)
    radius: Theme.radiusCard + Theme.s(4)
    color: !card ? "transparent" : on ? Qt.tint(Theme.layer2, Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)) : Theme.layer2
    Behavior on color { ColorAnim {} }

    Rectangle {
        anchors.fill: parent; radius: parent.radius
        visible: root.card
        color: Theme.text
        opacity: root.onArrow ? 0 : area.pressed ? 0.09 : area.containsMouse ? 0.05 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
    }
    Rectangle {
        id: disc
        x: root.round ? Math.round((root.width - width) / 2) : root.pad
        y: root.pad
        width: root.circle; height: width; radius: width / 2
        color: root.on ? Theme.primary : root.card ? Theme.layer4 : Theme.layer3
        Behavior on color { ColorAnim {} }
        Rectangle {
            anchors.fill: parent; radius: parent.radius
            visible: !root.card && !root.onText
            color: root.on ? Theme.textOnPrimary : Theme.text
            opacity: area.pressed ? 0.14 : area.containsMouse ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
        }
        Icon { anchors.centerIn: parent; visible: !root.busy; text: root.icon; size: Theme.s(20); fill: root.on; color: root.on ? Theme.textOnPrimary : Theme.text }
        Spinner { anchors.centerIn: parent; visible: root.busy; size: Theme.s(20); color: root.on ? Theme.textOnPrimary : Theme.text }
    }
    Column {
        visible: !root.round
        anchors { left: disc.right; leftMargin: Theme.s(10); right: arrow.left; rightMargin: Theme.s(root.card ? 4 : 0); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(1)
        Label { width: parent.width; text: root.label; color: root.onText ? Theme.primary : Theme.textHi; font.weight: Font.Medium }
        Label { width: parent.width; visible: text !== ""; text: root.status; color: Theme.textDim; font.pixelSize: Theme.s(11) }
    }
    Label {
        visible: root.round
        anchors { top: disc.bottom; topMargin: Theme.s(5) }
        width: parent.width; height: Theme.s(29)
        horizontalAlignment: Text.AlignHCenter
        text: root.label; wrapMode: Text.WordWrap; maximumLineCount: 2; font.pixelSize: Theme.s(11)
    }
    Item {
        id: arrow
        visible: root.card && root.hasMenu
        anchors { right: parent.right; rightMargin: root.card ? Theme.s(6) : 0; verticalCenter: parent.verticalCenter }
        width: visible ? Theme.s(24) : 0; height: Theme.s(32)
        Rectangle { anchors.fill: parent; radius: Theme.radiusControl; color: Theme.text; opacity: root.onArrow ? 0.1 : 0 }
        Icon { anchors.centerIn: parent; text: "chevron_right"; size: Theme.s(18); color: root.onArrow ? Theme.textHi : Theme.textDim }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => { if (root.hasMenu && (m.button === Qt.RightButton || root.onArrow || root.onText)) root.menuRequested(); else if (m.button === Qt.LeftButton) root.toggled(); }
    }
    ToolTipLabel { text: [root.label, root.status].filter(Boolean).join(" · "); shown: root.round && root.status !== "" && area.containsMouse }
}
