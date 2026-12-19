import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Página de detalle del sidebar (Wi-Fi, Bluetooth, sonido): volver, título, acceso a su página de Settings,
// interruptor y una lista.
Item {
    id: root
    property string title
    property bool enabledState: false
    property bool busy: false
    property bool showBack: true
    property string settingsPage: ""      // clave de la página de Settings que abre el engranaje
    property bool refreshable: false      // botón de refrescar (gira mientras `busy`)
    default property alias content: body.data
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
            Icon {
                id: refreshIcon
                text: root.refreshable ? "refresh" : "progress_activity"; size: Theme.s(18); color: Theme.textDim
                RotationAnimation on rotation { running: root.busy; loops: Animation.Infinite; from: 0; to: 360; duration: 1000 }
                Connections { target: root; function onBusyChanged() { if (!root.busy) refreshIcon.rotation = 0; } }
            }
        }
        BarButton {
            id: gear
            visible: root.settingsPage !== ""
            width: visible ? implicitWidth : 0
            anchors { right: sw.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
            tooltip: "More in Settings"
            Icon { text: "settings"; size: Theme.s(18); color: Theme.textDim }
            onClicked: { GlobalState.sidebarOpen = false; GlobalState.openSettings(root.settingsPage); }
        }
        Switch { id: sw; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            checked: root.enabledState; onToggled: root.toggleEnabled() }
    }
    Item {
        id: body
        anchors { top: header.bottom; topMargin: Theme.s(8); left: parent.left; right: parent.right; bottom: parent.bottom }
    }
}
