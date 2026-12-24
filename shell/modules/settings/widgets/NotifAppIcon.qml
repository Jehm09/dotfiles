import QtQuick
import Quickshell
import qs.common
import qs.common.widgets

// Icon of an app that sent notifications (an entry of Notifs.apps): its .desktop one, the one sent with
// each notification or, if none, its initial.
Rectangle {
    id: root
    property var app: ({})
    property real size: Theme.s(30)
    readonly property string source: {
        const icon = app?.icon ?? "";
        return AppIcons.forApp(app?.desktop) || (icon.startsWith("/") ? "file://" + icon
            : icon && AppIcons.isAppIcon(icon) ? Quickshell.iconPath(icon, true) : AppIcons.forApp(app?.name));
    }
    width: size; height: size; radius: Theme.s(8)
    anchors.verticalCenter: parent?.verticalCenter
    color: Theme.layer3
    AppIcon { id: icon; anchors.centerIn: parent; size: root.size * 0.64; source: root.source; visible: hasImage }
    Label {
        visible: !icon.hasImage
        anchors.centerIn: parent
        text: (root.app?.name ?? "?").charAt(0).toUpperCase()
        color: Theme.textHi; font.pixelSize: root.size * 0.45; font.weight: Font.DemiBold
    }
}
