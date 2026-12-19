import QtQuick
import qs.common
import qs.common.widgets

// Página de detalle del sidebar (Wi-Fi, Bluetooth): volver, título, interruptor y una lista.
Item {
    id: root
    property string title
    property bool enabledState: false
    property bool busy: false
    property bool showBack: true
    default property alias content: body.data
    signal back()
    signal toggleEnabled()

    Item {
        id: header
        width: parent.width; height: Theme.s(40)
        BarButton { id: backBtn; visible: root.showBack; width: visible ? implicitWidth : 0; anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(32); implicitHeight: Theme.s(32); Icon { text: "arrow_back"; size: Theme.s(19) } onClicked: root.back() }
        Label { anchors { left: backBtn.right; leftMargin: root.showBack ? Theme.s(8) : 0; verticalCenter: parent.verticalCenter }
            text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
        Icon {
            visible: root.busy
            anchors { right: sw.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            text: "progress_activity"; size: Theme.s(16); color: Theme.textDim
            RotationAnimation on rotation { running: root.busy; loops: Animation.Infinite; from: 0; to: 360; duration: 1000 }
        }
        Switch { id: sw; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            checked: root.enabledState; onToggled: root.toggleEnabled() }
    }
    Item {
        id: body
        anchors { top: header.bottom; topMargin: Theme.s(8); left: parent.left; right: parent.right; bottom: parent.bottom }
    }
}
