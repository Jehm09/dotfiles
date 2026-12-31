import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services

// Quick buttons. Which ones and in what order is chosen in Settings → Quick (sidebar.tiles). Those with details (network,
// bluetooth, audio) open them with their arrow or right click.
GridLayout {
    id: root
    signal openPage(string page)
    // "card": every button (two columns) · "row": the first three, with their state · "circle": the next five and "All"
    property string look: "card"
    readonly property int rowCount: 3
    readonly property int circleCount: 5
    columns: look === "row" ? 1 : look === "circle" ? circleCount + 1 : 2
    uniformCellWidths: true
    rowSpacing: Theme.s(8)
    columnSpacing: Theme.s(look === "circle" ? 2 : 8)

    readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wired: Networking.devices.values.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property var wifiNet: wifiDev ? (wifiDev.networks.values.find(n => n.connected) ?? null) : null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var btDevice: Bluetooth.devices.values.find(d => d.connected) ?? null
    // Connecting/disconnecting right now: the tile swaps its icon for the spinner
    readonly property int wifiChange: root.wired || !Networking.wifiEnabled || !root.wifiDev ? ConnectionState.Unknown
        : [ConnectionState.Connecting, ConnectionState.Disconnecting].includes(root.wifiDev.state) ? root.wifiDev.state : ConnectionState.Unknown
    readonly property var btBusy: Bluetooth.devices.values.find(d => d.pairing || d.state === BluetoothDeviceState.Connecting
        || d.state === BluetoothDeviceState.Disconnecting) ?? null
    readonly property int profile: PowerProfiles.profile
    function onOff(on) { return on ? "On" : "Off"; }

    readonly property var catalog: ({
        wifi: { icon: root.wired ? "lan" : Networking.wifiEnabled ? "wifi" : "wifi_off", label: root.wired ? "Ethernet" : "Wi-Fi",
            status: root.wired ? "Connected" : !Networking.wifiEnabled ? "Off"
                : root.wifiChange === ConnectionState.Connecting ? "Connecting…" : root.wifiChange === ConnectionState.Disconnecting ? "Disconnecting…"
                : root.wifiNet?.name ?? "Not connected",
            busy: root.wifiChange !== ConnectionState.Unknown,
            on: !!root.wired || (Networking.wifiEnabled && !!root.wifiNet), toggle: () => Networking.wifiEnabled = !Networking.wifiEnabled, page: "wifi" },
        bluetooth: { icon: !root.adapter?.enabled ? "bluetooth_disabled" : root.btDevice ? "bluetooth_connected" : "bluetooth",
            status: !root.adapter ? "Unavailable" : !root.adapter.enabled ? "Off"
                : root.btBusy?.pairing ? "Pairing…" : root.btBusy?.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                : root.btBusy ? "Connecting…" : root.btDevice?.name ?? "On",
            busy: !!root.adapter?.enabled && !!root.btBusy,
            on: root.adapter?.enabled ?? false, toggle: () => { if (root.adapter) root.adapter.enabled = !root.adapter.enabled; }, page: "bluetooth" },
        power: { icon: root.profile === PowerProfile.Performance ? "bolt" : root.profile === PowerProfile.PowerSaver ? "energy_savings_leaf" : "balance",
            status: root.profile === PowerProfile.Performance ? "Performance" : root.profile === PowerProfile.PowerSaver ? "Power saver" : "Balanced",
            on: root.profile !== PowerProfile.Balanced,
            toggle: () => PowerProfiles.profile = root.profile === PowerProfile.PowerSaver ? PowerProfile.Balanced
                : root.profile === PowerProfile.Balanced && PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.PowerSaver },
        idle: { icon: "coffee", status: root.onOff(Idle.inhibit), on: Idle.inhibit, toggle: () => Idle.toggle() },
        volume: { label: "Sound", icon: Audio.sinkMuted ? "volume_off" : "volume_up", status: Audio.sinkMuted ? "Muted" : Math.round(Audio.volume * 100) + "%",
            on: !Audio.sinkMuted, toggle: () => Audio.toggleMute(), page: "output" },
        mic: { icon: Audio.sourceMuted ? "mic_off" : "mic", status: Audio.sourceMuted ? "Muted" : Math.round(Audio.micVolume * 100) + "%",
            on: !Audio.sourceMuted, toggle: () => Audio.toggleMicMute(), page: "input" },
        darkMode: { icon: "dark_mode", status: root.onOff(Toggles.darkMode), on: Toggles.darkMode, toggle: () => Toggles.toggleDarkMode() },
        dnd: { icon: "do_not_disturb_on", status: root.onOff(GlobalState.doNotDisturb), on: GlobalState.doNotDisturb,
            toggle: () => GlobalState.doNotDisturb = !GlobalState.doNotDisturb },
        recognize: { icon: Toggles.recognizing ? "graphic_eq" : "music_note", status: Toggles.recognizing ? "Listening…" : "Tap to listen",
            on: Toggles.recognizing, toggle: () => Toggles.toggleRecognize() },
        nightLight: { icon: "nightlight", status: Toggles.nightLight ? Config.options.sidebar.nightLightTemp + " K" : "Off",
            on: Toggles.nightLight, toggle: () => Toggles.toggleNightLight() },
        gameMode: { icon: "sports_esports", status: root.onOff(Toggles.gameMode), on: Toggles.gameMode, toggle: () => Toggles.toggleGameMode() },
        colorPicker: { icon: "colorize", status: "Pick from screen", on: false, toggle: () => { GlobalState.panel = ""; Toggles.pickColor(); } },
        screenshot: { icon: "screenshot_region", status: "Select a region", on: false,
            toggle: () => { GlobalState.panel = ""; RegionTools.startAfterClose("copy"); } },
        record: { icon: Recorder.recording ? "stop_circle" : "screen_record", status: Recorder.recording ? "Recording" : "Select a region", on: Recorder.recording,
            toggle: () => { GlobalState.panel = ""; Recorder.recording ? Recorder.stop() : RegionTools.startAfterClose("record"); } }
    })

    // Edit mode (Settings → Quick): drag to reorder, × removes it
    property bool editMode: false
    readonly property var shown: Array.from(Config.options.sidebar.tiles).filter(id => root.catalog[id])
    // Without volume and mic: they have their own levels
    readonly property var main: shown.filter(id => id !== "volume" && id !== "mic")
    function moveTile(id, toIndex) {
        const list = shown.filter(x => x !== id);
        list.splice(Math.max(0, Math.min(toIndex, list.length)), 0, id);
        Config.options.sidebar.tiles = list;
    }
    function removeTile(id) { Config.options.sidebar.tiles = shown.filter(x => x !== id); }
    // Index of the button under a point (in grid coordinates), or -1
    function indexAt(px, py) {
        for (let i = 0; i < tiles.count; i++) {
            const c = tiles.itemAt(i);
            if (c && px >= c.x && px < c.x + c.width && py >= c.y && py < c.y + c.height) return i;
        }
        return -1;
    }
    property int dropIndex: -1

    Repeater {
        id: tiles
        model: root.look === "row" ? root.main.slice(0, root.rowCount) : root.look === "circle" ? root.main.slice(root.rowCount, root.rowCount + root.circleCount) : root.shown
        delegate: Item {
            id: cell
            required property string modelData
            required property int index
            readonly property var t: root.catalog[modelData]
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            implicitHeight: tile.implicitHeight
            z: editArea.drag.active ? 10 : 0

            Tile {
                id: tile
                width: cell.width; height: cell.height
                look: root.look
                icon: cell.t.icon; on: cell.t.on; busy: cell.t.busy ?? false
                label: cell.t.label ?? Toggles.nameOf(cell.modelData)
                status: cell.t.status
                hasMenu: !!cell.t.page
                onToggled: cell.t.toggle()
                onMenuRequested: if (cell.t.page) root.openPage(cell.t.page)
                opacity: editArea.drag.active ? 0.85 : 1
                scale: editArea.drag.active ? 1.04 : 1
                Behavior on scale { Anim { duration: Theme.ms(150) } }
            }
            // Where the dragged one would land
            Rectangle {
                anchors.fill: parent
                visible: root.editMode && root.dropIndex === cell.index && !editArea.drag.active
                radius: Theme.radiusCard
                color: "transparent"; border.width: 2; border.color: Theme.primary
            }
            MouseArea {
                id: editArea
                anchors.fill: parent
                enabled: root.editMode
                cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                drag.target: tile
                preventStealing: true   // inside Settings the page doesn't take the drag
                drag.threshold: Theme.s(4)
                onPositionChanged: {
                    if (!drag.active) return;
                    const p = tile.mapToItem(root, tile.width / 2, tile.height / 2);
                    root.dropIndex = root.indexAt(p.x, p.y);
                }
                onReleased: {
                    if (drag.active || tile.x !== 0 || tile.y !== 0) {
                        const target = root.dropIndex;
                        root.dropIndex = -1;
                        tile.x = 0; tile.y = 0;
                        if (target >= 0 && target !== cell.index) root.moveTile(cell.modelData, target);
                    }
                }
            }
            // Remove it from the controls
            Rectangle {
                visible: root.editMode
                anchors { right: parent.right; top: parent.top; margins: -Theme.s(5) }
                width: Theme.s(20); height: width; radius: width / 2
                color: removeArea.containsMouse ? Theme.error : Theme.layer4
                border.width: 1; border.color: Theme.line
                Icon { anchors.centerIn: parent; text: "close"; size: Theme.s(13); color: removeArea.containsMouse ? Theme.textOnError : Theme.text }
                MouseArea { id: removeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.removeTile(cell.modelData) }
            }
        }
    }
    Tile {
        visible: root.look === "circle"
        look: "circle"; icon: "apps"; label: "All"
        Layout.fillWidth: true
        onToggled: root.openPage("tiles")
    }
}
