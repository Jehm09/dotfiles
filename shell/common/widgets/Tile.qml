import QtQuick
import qs.common

// Quick button. A card with icon, name and state: a click toggles, its arrow (or right click) opens the details.
// `bare` = only the circle, with the name in a tooltip (sidebar rail).
Rectangle {
    id: root
    property string icon
    property string label
    property string status
    property bool on: false
    property bool bare: false
    property bool hasMenu: false
    property bool busy: false
    signal toggled()
    signal menuRequested()

    readonly property int pad: bare ? 0 : Theme.s(9)
    readonly property int circle: Theme.s(bare ? 44 : 40)
    readonly property bool onArrow: !bare && hasMenu && area.containsMouse && area.mouseX > width - Theme.s(34)
    implicitWidth: circle
    implicitHeight: circle + pad * 2
    radius: bare ? circle / 2 : Theme.radiusCard + Theme.s(4)
    color: bare ? "transparent" : on ? Qt.tint(Theme.layer2, Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)) : Theme.layer2
    Behavior on color { ColorAnim {} }

    Rectangle {
        anchors.fill: parent; radius: parent.radius
        visible: !root.bare
        color: Theme.text
        opacity: root.onArrow ? 0 : area.pressed ? 0.09 : area.containsMouse ? 0.05 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
    }
    Rectangle {
        id: disc
        x: root.pad; anchors.verticalCenter: parent.verticalCenter
        width: root.circle; height: width; radius: width / 2
        color: root.on ? Theme.primary : root.bare ? Theme.layer3 : Theme.layer4
        Behavior on color { ColorAnim {} }
        Rectangle {
            anchors.fill: parent; radius: parent.radius
            visible: root.bare
            color: root.on ? Theme.textOnPrimary : Theme.text
            opacity: area.pressed ? 0.14 : area.containsMouse ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
        }
        Icon { anchors.centerIn: parent; visible: !root.busy; text: root.icon; size: Theme.s(20); fill: root.on; color: root.on ? Theme.textOnPrimary : Theme.text }
        Spinner { anchors.centerIn: parent; visible: root.busy; size: Theme.s(20); color: root.on ? Theme.textOnPrimary : Theme.text }
    }
    Column {
        visible: !root.bare
        anchors { left: disc.right; leftMargin: Theme.s(10); right: arrow.left; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(1)
        Label { width: parent.width; text: root.label; color: Theme.textHi; font.weight: Font.Medium }
        Label { width: parent.width; visible: text !== ""; text: root.status; color: Theme.textDim; font.pixelSize: Theme.s(11) }
    }
    Item {
        id: arrow
        visible: !root.bare && root.hasMenu
        anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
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
        onClicked: m => { if (root.hasMenu && (m.button === Qt.RightButton || root.onArrow)) root.menuRequested(); else if (m.button === Qt.LeftButton) root.toggled(); }
    }
    ToolTipLabel { text: [root.label, root.status].filter(Boolean).join(" · "); shown: root.bare && area.containsMouse }
}
