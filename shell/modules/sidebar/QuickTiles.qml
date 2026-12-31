import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services

// Quick buttons. Which ones, in what order and what size is chosen in Settings → Quick
// (sidebar.tiles / sidebar.wide). Small = a sixth of a row, icon only; wide = half a row with
// name and state. Those with details (network, bluetooth, audio) open them with the arrow or right click.
GridLayout {
    id: root
    signal openPage(string page)
    // Single row of round, icon-only buttons with the first ones; the last one asks for the rest
    property bool compact: false
    readonly property int roundSize: Theme.s(46)
    readonly property int roundCount: 7
    signal expandRequested()
    columns: compact ? roundCount : 6
    rowSpacing: Theme.s(6)
    columnSpacing: compact ? (width - roundSize * roundCount) / (roundCount - 1) : Theme.s(6)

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
        volume: { icon: Audio.sinkMuted ? "volume_off" : "volume_up", status: Audio.sinkMuted ? "Muted" : Math.round(Audio.volume * 100) + "%",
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
        colorPicker: { icon: "colorize", status: "Pick from screen", on: false, toggle: () => { GlobalState.sidebarOpen = false; Toggles.pickColor(); } },
        screenshot: { icon: "screenshot_region", status: "Select a region", on: false,
            toggle: () => { GlobalState.sidebarOpen = false; RegionTools.startAfterClose("copy"); } },
        record: { icon: Recorder.recording ? "stop_circle" : "screen_record", status: Recorder.recording ? "Recording" : "Select a region", on: Recorder.recording,
            toggle: () => { GlobalState.sidebarOpen = false; Recorder.recording ? Recorder.stop() : RegionTools.startAfterClose("record"); } }
    })

    // Edit mode (Settings → Quick): drag to reorder, right click toggles small/wide, × removes it
    property bool editMode: false
    readonly property var shown: Array.from(Config.options.sidebar.tiles).filter(id => root.catalog[id])
    function moveTile(id, toIndex) {
        const list = shown.filter(x => x !== id);
        list.splice(Math.max(0, Math.min(toIndex, list.length)), 0, id);
        Config.options.sidebar.tiles = list;
    }
    function toggleWide(id) {
        const wide = Array.from(Config.options.sidebar.wide);
        Config.options.sidebar.wide = wide.includes(id) ? wide.filter(x => x !== id) : [...wide, id];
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
        model: root.compact ? root.shown.slice(0, root.roundCount - 1) : root.shown
        delegate: Item {
            id: cell
            required property string modelData
            required property int index
            readonly property var t: root.catalog[modelData]
            readonly property bool wide: !root.compact && Array.from(Config.options.sidebar.wide).includes(modelData)
            Layout.columnSpan: wide ? 3 : 1
            Layout.fillWidth: !root.compact
            implicitWidth: root.compact ? root.roundSize : 0
            implicitHeight: root.compact ? root.roundSize : tile.implicitHeight
            z: editArea.drag.active ? 10 : 0

            Tile {
                id: tile
                width: cell.width; height: cell.height
                round: root.compact
                icon: cell.t.icon; on: cell.t.on; busy: cell.t.busy ?? false
                label: cell.wide ? (cell.t.label ?? Toggles.nameOf(cell.modelData)) : ""
                status: cell.wide ? cell.t.status : ""
                hasMenu: cell.wide && !!cell.t.page
                tooltip: cell.wide || root.editMode ? "" : Toggles.nameOf(cell.modelData)
                onToggled: cell.t.toggle()
                onMenuRequested: if (cell.t.page) root.openPage(cell.t.page)
                opacity: editArea.drag.active ? 0.85 : 1
                scale: editArea.drag.active ? 1.04 : 1
                Behavior on scale { Anim { duration: 150 } }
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
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                drag.target: tile
                preventStealing: true   // inside Settings the page doesn't take the drag
                drag.threshold: Theme.s(4)
                onClicked: ev => { if (ev.button === Qt.RightButton) root.toggleWide(cell.modelData); }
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
            // Remove it from the sidebar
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
        visible: root.compact
        implicitWidth: root.roundSize; implicitHeight: root.roundSize
        round: true
        icon: "expand_more"
        tooltip: "All buttons"
        onToggled: root.expandRequested()
    }
}
