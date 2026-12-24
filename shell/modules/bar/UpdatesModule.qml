import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Packages to update, update in progress or pending reboot; hidden when there's nothing.
// Click: Settings → Update.
BarButton {
    id: root
    // The bar zone leaves no gap when there's nothing to show
    readonly property bool shown: Updates.count > 0 || Updates.busy || Updates.rebootReasons.length > 0
    tooltip: Updates.busy ? "Updating the system…"
        : Updates.count > 0 ? `${Updates.count} updates` + (Updates.news.length > 0 ? " · Arch news to read first" : "")
        : "Reboot to finish the last update"
    onClicked: GlobalState.openSettings("update")
    Icon {
        visible: !Updates.busy
        anchors.verticalCenter: parent.verticalCenter
        text: Updates.count > 0 ? "deployed_code" : "restart_alt"
        color: Updates.news.length > 0 ? Theme.error : Theme.tertiary
    }
    Spinner { visible: Updates.busy; anchors.verticalCenter: parent.verticalCenter; color: Theme.tertiary }
    // Counts from the old number to the new one (when checking for updates or installing)
    CountText { visible: Updates.count > 0 && !Updates.busy; value: Updates.count; color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
}
