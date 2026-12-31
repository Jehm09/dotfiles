import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Detail page of a panel (Wi-Fi, Bluetooth, sound): back, title, shortcut to its Settings page,
// switch and a list.
Item {
    id: root
    property string title
    property bool enabledState: false
    property bool busy: false
    property bool showBack: true
    property bool showSwitch: true
    property string settingsPage: ""      // key of the Settings page the gear opens
    property bool refreshable: false      // refresh button (spins while `busy`)
    property real bodyHeight: Theme.s(300)      // what its content needs; with less, it scrolls
    default property alias content: body.data
    implicitHeight: header.height + Theme.s(8) + bodyHeight
    signal back()
    signal toggleEnabled()
    signal refresh()

    Item {
        id: header
        width: parent.width; height: Theme.s(40)
        BarButton { id: backBtn; visible: root.showBack; width: visible ? implicitWidth : 0; anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(32); implicitHeight: Theme.s(32); Icon { text: "arrow_back"; size: Theme.s(19) } onClicked: root.back() }
        Label { anchors { left: backBtn.right; leftMargin: root.showBack ? Theme.s(8) : 0; verticalCenter: parent.verticalCenter }
            text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
        BarButton {
            id: refreshBtn
            visible: root.refreshable || root.busy
            enabled: root.refreshable && root.enabledState
            anchors { right: gear.left; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
            implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
            tooltip: root.refreshable ? "Refresh" : ""
            onClicked: root.refresh()
            Icon { visible: !root.busy; text: "refresh"; size: Theme.s(18); color: Theme.textDim }
            Spinner { visible: root.busy; size: Theme.s(18); color: Theme.textDim }
        }
        BarButton {
            id: gear
            visible: root.settingsPage !== ""
            width: visible ? implicitWidth : 0
            anchors { right: sw.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
            tooltip: "More in Settings"
            Icon { text: "settings"; size: Theme.s(18); color: Theme.textDim }
            onClicked: { GlobalState.panel = ""; GlobalState.openSettings(root.settingsPage); }
        }
        Switch { id: sw; visible: root.showSwitch; width: visible ? implicitWidth : 0; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            checked: root.enabledState; onToggled: root.toggleEnabled() }
    }
    Item {
        id: body
        anchors { top: header.bottom; topMargin: Theme.s(8); left: parent.left; right: parent.right; bottom: parent.bottom }
    }
}
