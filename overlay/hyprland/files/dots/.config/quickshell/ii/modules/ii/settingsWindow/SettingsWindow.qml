import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.settings

/**
 * Settings dentro del shell: una sola ventana, que se crea al abrirla y se destruye al cerrarla (cerrada no
 * ocupa memoria; abierta reutiliza Qt, fuentes, tema y servicios que el shell ya tiene cargados, en lugar
 * de los ~200 MB de un proceso aparte). La abre scripts/settings/open.sh por IPC, que además la trae al
 * workspace actual si estaba en otro.
 */
Scope {
    id: root
    property bool open: false
    property string startPage: ""

    function show(page) {
        if (root.open) {
            windowLoader.item?.content.showPage(page);
            return;
        }
        root.startPage = page ?? "";
        root.open = true;
    }

    LazyLoader {
        id: windowLoader
        active: root.open

        FloatingWindow {
            id: settingsWindow
            property alias content: settingsContent
            visible: true
            title: "illogical-impulse Settings"
            implicitWidth: 1100
            implicitHeight: 750
            minimumSize: Qt.size(750, 500)
            color: Appearance.m3colors.m3background
            // Cerrada desde Hyprland (atajo de cerrar ventana) o con la ✕ de la página.
            onClosed: root.open = false

            SettingsContent {
                id: settingsContent
                anchors.fill: parent
                startPage: root.startPage
                onCloseRequested: root.open = false
            }
        }
    }

    IpcHandler {
        target: "settings"

        function open(page: string): void {
            root.show(page);
        }

        function close(): void {
            root.open = false;
        }

        function isOpen(): bool {
            return root.open;
        }
    }
}
