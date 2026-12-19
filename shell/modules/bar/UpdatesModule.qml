import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Paquetes por actualizar; se oculta si no hay.
BarButton {
    // La zona de la barra no deja hueco cuando no hay nada que mostrar
    readonly property bool shown: Updates.count > 0
    Icon { text: "deployed_code"; color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
    Label { text: Updates.count; color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
}
