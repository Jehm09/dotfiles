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
                anchors { left: ic.right; leftMargin: Theme.s(10); right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: row.modelData.name; color: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.text; font.weight: row.modelData.connected ? Font.Medium : Font.Normal }
                Label {
                    visible: text !== ""; width: parent.width; font.pixelSize: Theme.s(11)
                    color: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.textDim
                    text: row.modelData.pairing ? "Pairing…"
                        : row.modelData.connected ? "Connected" + (row.modelData.batteryAvailable ? ` · ${Math.round(row.modelData.battery * 100)}%` : "")
                        : row.modelData.paired ? "Paired" : "Tap to pair"
                }
            }
            MouseArea {
                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const d = row.modelData;
                    if (d.connected) d.disconnect();
                    else if (d.paired) d.connect();
                    else { d.trusted = true; d.pair(); }
                }
            }
        }
        Label { anchors.centerIn: parent; visible: list.count === 0; text: root.enabledState ? "Searching…" : "Bluetooth is off"; color: Theme.outline }
    }
}
