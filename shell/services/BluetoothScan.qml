pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Sole owner of Bluetooth discovery. Quickshell calls StartDiscovery/StopDiscovery on every assignment,
// even when already discovering, and BlueZ answers "Operation already in progress": here it's only requested on change.
Singleton {
    id: root
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property bool scanning: adapter?.discovering ?? false
    // Who wants discovery now (open pages)
    property var holders: ({})
    readonly property bool wanted: enabled && Object.keys(holders).length > 0
    // The last thing this shell asked BlueZ for
    property bool sent: false

    function hold(key: string, on: bool): void {
        const h = Object.assign({}, holders);
        if (on) h[key] = true; else delete h[key];
        holders = h;
        apply.restart();
    }

    // When the adapter turns off BlueZ stops discovery itself; same if it's stopped from outside
    onEnabledChanged: if (!enabled) sent = false
    onScanningChanged: if (!scanning && sent && !apply.running) sent = false

    // Batches quick changes (opening the page and powering the adapter) into a single call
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
