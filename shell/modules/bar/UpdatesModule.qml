import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Paquetes por actualizar, actualización en curso o reinicio pendiente; se oculta si no hay nada.
// Clic: Settings → Update.
BarButton {
    id: root
    // La zona de la barra no deja hueco cuando no hay nada que mostrar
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
    // Cuenta del número viejo al nuevo (al buscar actualizaciones o al instalar)
    CountText { visible: Updates.count > 0 && !Updates.busy; value: Updates.count; color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
}
