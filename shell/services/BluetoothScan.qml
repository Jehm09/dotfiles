pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Única dueña de la búsqueda Bluetooth. Quickshell llama StartDiscovery/StopDiscovery en cada asignación,
// aunque ya esté buscando, y BlueZ responde "Operation already in progress": acá solo se pide si cambia.
Singleton {
    id: root
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property bool scanning: adapter?.discovering ?? false
    // Quién quiere buscar ahora (páginas abiertas)
    property var holders: ({})
    readonly property bool wanted: enabled && Object.keys(holders).length > 0
    // Lo último que se le pidió a BlueZ desde este shell
    property bool sent: false

    function hold(key: string, on: bool): void {
        const h = Object.assign({}, holders);
        if (on) h[key] = true; else delete h[key];
        holders = h;
        apply.restart();
    }

    // Al apagarse el adaptador BlueZ corta la búsqueda solo; si se corta por fuera, también
    onEnabledChanged: if (!enabled) sent = false
    onScanningChanged: if (!scanning && sent && !apply.running) sent = false

    // Junta los cambios seguidos (abrir la página y encender el adaptador) en una sola llamada
    Timer {
        id: apply
        interval: 150
        onTriggered: {
            const want = root.wanted;
            if (!root.adapter || want === root.sent || (want && !root.enabled)) return;
            root.sent = want;
            root.adapter.discovering = want;
        }
    }
}
