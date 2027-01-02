import QtQuick
import qs.common
import qs.common.widgets

// An icon of the tray: an app's or a minimized window's.
BarButton {
    id: button
    property string iconSource
    property alias fallback: icon.fallback
    // Its app is gone before the icon finishes leaving: it keeps the last picture
    property string lastSource
    onIconSourceChanged: if (iconSource !== "") lastSource = iconSource
    implicitWidth: Theme.s(25)
    implicitHeight: Theme.s(25)
    radius: Theme.radiusSmall
    TrayIcon { id: icon; source: button.lastSource }
}
