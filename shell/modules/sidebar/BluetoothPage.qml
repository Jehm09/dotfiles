import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs.common
import qs.common.widgets
import qs.services

// Dispositivos Bluetooth: conectados, luego emparejados, luego los encontrados al buscar.
DetailPage {
    id: root
    settingsPage: "bluetooth"
    title: "Bluetooth"
    readonly property var adapter: Bluetooth.defaultAdapter
    enabledState: adapter?.enabled ?? false
    busy: adapter?.discovering ?? false
    refreshable: true
    onToggleEnabled: if (adapter) adapter.enabled = !adapter.enabled
    onRefresh: BluetoothScan.hold("sidebar", true)
    // Buscar solo mientras está a la vista (por binding: también si la página nace visible)
    readonly property bool wantScan: visible && (adapter?.enabled ?? false)
    onWantScanChanged: BluetoothScan.hold("sidebar", wantScan)
    Component.onCompleted: if (wantScan) BluetoothScan.hold("sidebar", true)
    Component.onDestruction: BluetoothScan.hold("sidebar", false)

    readonly property var devices: [...Bluetooth.devices.values]
        .filter(d => d.name && (d.paired || d.connected || d.name !== d.address))
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))

    // Intentos de conectar/emparejar por dirección: { kind: "connect" | "pair", t, failed }. Va en la página y no en
    // la fila: la lista se reordena al cambiar el estado y las filas se recrean. BlueZ no avisa el fallo: se ve
    // porque el dispositivo vuelve a desconectado (o deja de emparejar) sin lograrlo, o porque pasan 25 s.
    property var attempts: ({})
    function setAttempt(address, value) {
        const a = Object.assign({}, attempts);
        if (value) a[address] = value; else delete a[address];
        attempts = a;
    }
    function tap(d) {
        if (d.connected) { setAttempt(d.address, null); d.disconnect(); }
        else if (d.paired) { setAttempt(d.address, { kind: "connect", t: Date.now() }); d.connect(); }
        else { setAttempt(d.address, { kind: "pair", t: Date.now() }); d.trusted = true; d.pair(); }
    }
    Timer {
        interval: 500; repeat: true
        running: Object.keys(root.attempts).length > 0
        onTriggered: {
            const now = Date.now();
            for (const [address, at] of Object.entries(root.attempts)) {
                const d = Bluetooth.devices.values.find(x => x.address === address);
                const age = now - at.t;
                if (at.failed) { if (age > 6000) root.setAttempt(address, null); continue; }
                const done = at.kind === "pair" ? d?.paired : d?.connected;
                // 1,5 s de gracia: BlueZ tarda en pasar a "conectando"
                const gaveUp = !d || age > 25000 || (age > 1500 && (at.kind === "pair" ? !d.pairing : d.state === BluetoothDeviceState.Disconnected));
                if (done) root.setAttempt(address, null);
                else if (gaveUp) root.setAttempt(address, { kind: at.kind, t: now, failed: true });
            }
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        spacing: Theme.s(2)
        model: root.devices
        section.property: "paired"
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property var attempt: root.attempts[modelData.address] ?? null
            readonly property bool failed: !!attempt?.failed
            readonly property bool working: !failed && (modelData.pairing || modelData.state === BluetoothDeviceState.Connecting
                || modelData.state === BluetoothDeviceState.Disconnecting || !!attempt)
            width: list.width
            height: Theme.s(44)
            radius: Theme.radiusControl
            color: modelData.connected ? Theme.primaryContainer : hov.hovered ? Theme.layer3 : "transparent"
            HoverHandler { id: hov }
            AppIcon {
                id: ic
                x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
                size: Theme.s(18)
                source: ""
                fallback: ({ "audio-headset": "headphones", "audio-headphones": "headphones", "input-mouse": "mouse",
                    "input-keyboard": "keyboard", "input-gaming": "sports_esports", "phone": "smartphone", "audio-card": "speaker" })[row.modelData.icon] ?? "bluetooth"
                tint: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.text
            }
            Column {
                anchors { left: ic.right; leftMargin: Theme.s(10); right: busySpin.visible ? busySpin.left : parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: row.modelData.name; color: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.text; font.weight: row.modelData.connected ? Font.Medium : Font.Normal }
                Label {
                    visible: text !== ""; width: parent.width; font.pixelSize: Theme.s(11)
                    color: row.failed ? Theme.error : row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.textDim
                    text: row.failed ? (row.attempt.kind === "pair" ? "Failed to pair · put it in pairing mode" : "Failed to connect")
                        : row.modelData.pairing || row.attempt?.kind === "pair" ? "Pairing…"
                        : row.modelData.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                        : row.modelData.state === BluetoothDeviceState.Connecting || (row.attempt && !row.modelData.connected) ? "Connecting…"
                        : row.modelData.connected ? "Connected" + (row.modelData.batteryAvailable ? ` · ${Math.round(row.modelData.battery * 100)}%` : "")
                        : row.modelData.paired ? "Paired" : "Tap to pair"
                }
            }
            Spinner {
                id: busySpin
                visible: row.working
                anchors { right: parent.right; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                size: Theme.s(16); color: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.primary
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                enabled: !row.working
                onClicked: root.tap(row.modelData)
            }
        }
        Label { anchors.centerIn: parent; visible: list.count === 0; text: root.enabledState ? "Searching…" : "Bluetooth is off"; color: Theme.outline }
    }
}
