import QtQuick
import Quickshell
import qs.common
import qs.common.widgets

// Ícono de una app que mandó notificaciones (entrada de Notifs.apps): el de su .desktop, el que manda en
// cada aviso o, si no hay, su inicial.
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
