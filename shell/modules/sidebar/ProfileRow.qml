import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// You and how long the PC has been on.
Item {
    id: root
    readonly property string userName: { const u = Quickshell.env("USER") || "?"; return u[0].toUpperCase() + u.slice(1); }
    implicitHeight: Theme.s(36)

    Avatar {
        id: avatar
        width: Theme.s(36); height: width
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {
            anchors.fill: parent; radius: width / 2
            color: Theme.primaryContainer
            Label { anchors.centerIn: parent; text: root.userName[0]; color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold }
        }
    }
    Label {
        id: nameLabel
        anchors { left: avatar.right; leftMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
        width: Math.min(implicitWidth, root.width / 2)
        text: root.userName; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold
    }
    Label {
        anchors { left: nameLabel.right; leftMargin: Theme.s(8); right: parent.right; baseline: nameLabel.baseline }
        text: Uptime.text; color: Theme.textDim; font.pixelSize: Theme.s(12)
    }
}
