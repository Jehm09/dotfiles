pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Bluetooth, como el del shell viejo: conectados arriba, emparejados con Conectar / Olvidar y los encontrados
// al buscar para emparejar. "Settings" de un emparejado abre alias (dos controles iguales se distinguen),
// batería, MAC, confianza, despertar, bloqueo y volumen fijo al conectarse. Mientras la página está abierta
// corre el agente de emparejamiento (scripts/bluetooth/bt_agent.py), que pasa acá los códigos a confirmar.
Page {
    id: page
    title: "Bluetooth"
    description: "Connected and paired devices, pairing new ones and per-device options."

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter?.enabled ?? false
    readonly property bool scanning: adapter?.discovering ?? false
    readonly property var devices: adapter?.devices.values ?? []
    readonly property var connectedDevices: devices.filter(d => d.connected).sort(byName)
    readonly property var pairedDevices: devices.filter(d => d.paired && !d.connected).sort(byName)
    readonly property var discovered: devices.filter(d => !d.paired && !d.connected)
    readonly property var namedDiscovered: discovered.filter(d => !unnamed(d)).sort(byName)
    readonly property var shownDiscovered: showUnnamed ? [...namedDiscovered, ...discovered.filter(d => unnamed(d))] : namedDiscovered

    property bool showUnnamed: false
    property BluetoothDevice selected: null       // dispositivo en la ventana de ajustes
    property BluetoothDevice pairingDevice: null  // emparejando ahora
    property string confirmForget: ""             // dirección a la que se le pidió confirmar "Olvidar"
    property string error: ""
    property var request: null                    // pedido del agente: {id, event, address, passkey}

    function byName(a, b) { return (a.name ?? "").localeCompare(b.name ?? ""); }
    function unnamed(d) { return !d.deviceName || /^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/.test(d.name); }
    function deviceByAddress(address) { return devices.find(d => d.address.toUpperCase() === (address ?? "").toUpperCase()) ?? null; }
    function typeName(icon) {
        return ({ "audio-headset": "Headset", "audio-headphones": "Headphones", "audio-card": "Speaker", "input-gaming": "Game controller",
                  "input-keyboard": "Keyboard", "input-mouse": "Mouse", "input-tablet": "Drawing tablet", "phone": "Phone",
                  "computer": "Computer", "video-display": "TV / display", "printer": "Printer", "camera-photo": "Camera",
                  "camera-video": "Camera", "modem": "Modem", "network-wireless": "Network device" })[icon] ?? "Device";
    }
    function typeIcon(icon) {
        return ({ "audio-headset": "headset_mic", "audio-headphones": "headphones", "audio-card": "speaker", "input-gaming": "sports_esports",
                  "input-keyboard": "keyboard", "input-mouse": "mouse", "input-tablet": "draw", "phone": "smartphone",
                  "computer": "computer", "video-display": "tv", "printer": "print", "camera-photo": "photo_camera",
                  "camera-video": "videocam" })[icon] ?? "bluetooth";
    }
    // Batería: la que informa BlueZ; si no (los DualSense la dan por el kernel), la de UPower por su MAC
    function battery(d) {
        if (!d) return -1;
        if (d.batteryAvailable) return Math.round(d.battery * 100);
        const address = d.address.toLowerCase();
        const up = UPower.devices.values.find(u => (u.nativePath ?? "").toLowerCase().includes(address));
        return up && up.isPresent ? Math.round(up.percentage * 100) : -1;
    }
    function statusLine(d, inConnected) {
        const level = battery(d);
        const state = d.state === BluetoothDeviceState.Connecting ? "Connecting…"
            : d.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
            : d.connected ? (inConnected ? "" : "Connected") : d.paired ? "Not connected" : "";
        return [typeName(d.icon), state, level >= 0 ? `Battery ${level}%` : ""].filter(x => x).join(" · ");
    }
    function startScan() {
        if (!adapter || !powered) return;
        adapter.discovering = true;
        scanStop.restart();
    }
    function pair(d) { error = ""; pairingDevice = d; d.pair(); }
    function forget(d) {
        if (confirmForget !== d.address) { confirmForget = d.address; return; }
        confirmForget = "";
        if (selected === d) settingsModal.close();
        d.forget();
    }
    function openSettings(d) { confirmForget = ""; selected = d; aliasField.text = d.name; settingsModal.open = true; }
    function answer(reply) {
        if (request) agent.write(`${request.id} ${reply}\n`);
        request = null;
        pairModal.open = false;
    }

    // Busca solo mientras la página está abierta, y se detiene sola (gasta batería y radio)
    Component.onCompleted: startScan()
    Component.onDestruction: if (scanning) adapter.discovering = false
    onPoweredChanged: if (powered) startScan()
    Timer { id: scanStop; interval: 30000; onTriggered: if (page.scanning) page.adapter.discovering = false }

    // Agente de emparejamiento: confirma códigos con la persona en vez de fallar
    Process {
        id: agent
        running: page.powered
        stdinEnabled: true
        command: ["python3", Quickshell.shellPath("scripts/bluetooth/bt_agent.py")]
        stdout: SplitParser {
            onRead: line => {
                let ev;
                try { ev = JSON.parse(line); } catch (e) { return; }
                if (ev.event === "cancel") { page.request = null; pairModal.open = false; }
                else if (ev.event === "error") page.error = `Pairing helper failed: ${ev.message}`;
                else if (ev.event !== "ready") { page.request = ev; pairModal.open = true; }
            }
        }
    }
    // Al terminar de emparejar: confiar (para que se reconecte solo) y conectar
    Connections {
        target: page.pairingDevice
        function onPairedChanged() {
            const d = page.pairingDevice;
            if (!d?.paired) return;
            d.trusted = true;
            d.connect();
            page.pairingDevice = null;
            page.request = null;
            pairModal.open = false;
        }
        function onPairingChanged() { if (!page.pairingDevice?.pairing) pairCheck.restart(); }
    }
    Timer {
        id: pairCheck
        interval: 1500
        onTriggered: {
            const d = page.pairingDevice;
            if (!d || d.paired || d.pairing) return;
            page.error = `Couldn't pair with ${d.name}. Put it in pairing mode and try again.`;
            page.pairingDevice = null;
            page.request = null;
            pairModal.open = false;
        }
    }

    // ---------- piezas ----------
    component Empty: Label { topPadding: Theme.s(12); bottomPadding: Theme.s(12); color: Theme.textDim }
    component Detail: Row {
        property string label
        property string value
        visible: value !== ""
        width: parent?.width ?? 0
        spacing: Theme.s(10)
        Label { width: Theme.s(110); text: parent.label; color: Theme.textDim; font.pixelSize: Theme.s(12) }
        Label { width: parent.width - Theme.s(120); text: parent.value; color: Theme.text; font.pixelSize: Theme.s(12); wrapMode: Text.WrapAnywhere; elide: Text.ElideNone }
    }
    // Fila de un dispositivo: ícono, nombre, estado y acciones a la vista
    component DeviceRow: Rectangle {
        id: row
        required property BluetoothDevice modelData
        required property Item pg            // la página (los componentes en línea no ven sus ids)
        property bool inConnected: false
        readonly property BluetoothDevice d: modelData
        readonly property bool busy: d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting
        readonly property bool pairing: d.pairing || pg.pairingDevice === d
        width: parent?.width ?? 0
        height: Theme.s(54)
        radius: Theme.radiusControl
        color: hov.hovered ? Theme.layer2 : "transparent"
        Behavior on color { ColorAnim { duration: 120 } }
        HoverHandler { id: hov }
        Rectangle {
            id: badge
            x: Theme.s(6); anchors.verticalCenter: parent.verticalCenter
            width: Theme.s(36); height: width; radius: width / 2
            color: row.d.connected ? Theme.primaryContainer : Theme.layer2
            Icon { anchors.centerIn: parent; text: row.pg.typeIcon(row.d.icon); fill: row.d.connected; size: Theme.s(19); color: row.d.connected ? Theme.onPrimaryContainer : Theme.textDim }
        }
        Column {
            anchors { left: badge.right; leftMargin: Theme.s(12); right: acts.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            Label { width: parent.width; text: row.d.name; color: Theme.textHi; font.weight: Font.Medium }
            Label { width: parent.width; visible: text !== ""; text: row.pairing ? "Pairing…" : row.pg.statusLine(row.d, row.inConnected); color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
        }
        Row {
            id: acts
            anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
            spacing: Theme.s(6)
            ActionButton { visible: row.d.paired; icon: "tune"; text: row.inConnected ? "Settings" : ""; onClicked: row.pg.openSettings(row.d) }
            ActionButton {
                visible: row.d.paired && !row.d.connected
                readonly property bool confirming: row.pg.confirmForget === row.d.address
                icon: confirming ? "warning" : "delete"; text: confirming ? "Forget it?" : "Forget"
                onClicked: row.pg.forget(row.d)
            }
            ActionButton {
                visible: row.d.paired
                icon: row.d.connected ? "link_off" : "link"; text: row.d.connected ? "Disconnect" : "Connect"; primary: !row.d.connected
                spinning: row.busy; enabled: !row.busy && !row.d.blocked
                onClicked: row.d.connected ? row.d.disconnect() : row.d.connect()
            }
            ActionButton {
                visible: !row.d.paired
                icon: "add_link"; text: row.pairing ? "Pairing…" : "Pair"; primary: true
                spinning: row.pairing; enabled: !row.pairing && row.pg.pairingDevice === null
                onClicked: row.pg.pair(row.d)
            }
        }
    }

    Notice { visible: page.error !== ""; icon: "error"; tone: Theme.error; text: page.error; action: "Dismiss"; onActed: page.error = "" }

    Section {
        icon: "bluetooth"; title: "Bluetooth"
        Empty { visible: !page.adapter; text: "No Bluetooth adapter found" }
        SettingRow { visible: !!page.adapter; divider: false; icon: page.powered ? "bluetooth" : "bluetooth_disabled"; label: "Bluetooth"
            description: page.adapter?.name ? `This computer shows up as "${page.adapter.name}"` : ""
            Switch { checked: page.powered; onToggled: page.adapter.enabled = !page.powered } }
        SettingRow { visible: page.powered; icon: "visibility"; label: "Visible to other devices"
            description: "Lets a phone or another computer find this one to pair. Turns off on its own after a few minutes."
            Switch { checked: page.adapter?.discoverable ?? false; onToggled: page.adapter.discoverable = !page.adapter.discoverable } }
    }

    Section {
        visible: page.powered
        icon: "bluetooth_connected"; title: "Connected devices"
        Empty { visible: page.connectedDevices.length === 0; text: "No devices connected" }
        Repeater { model: page.connectedDevices; delegate: DeviceRow { pg: page; inConnected: true } }
        Item { width: 1; height: Theme.s(4) }
    }

    Section {
        visible: page.powered
        icon: "devices_other"; title: "Paired devices"
        Empty { visible: page.pairedDevices.length === 0; text: page.connectedDevices.length > 0 ? "All paired devices are connected" : "No paired devices" }
        Repeater { model: page.pairedDevices; delegate: DeviceRow { pg: page } }
        Item { width: 1; height: Theme.s(4) }
    }

    Section {
        visible: page.powered
        icon: "bluetooth_searching"; title: "Available devices"
        actions: ActionButton { icon: "refresh"; text: page.scanning ? "Searching…" : "Search again"; spinning: page.scanning; onClicked: page.startScan() }
        Label { width: parent.width; topPadding: Theme.s(10); text: "Put the device in pairing mode so it shows up here (a PS5 controller: hold Create + PS until the light blinks)."
            color: Theme.textDim; font.pixelSize: Theme.s(12); wrapMode: Text.WordWrap; elide: Text.ElideNone }
        Empty { visible: page.shownDiscovered.length === 0; text: page.scanning ? "Searching…" : "No new devices found" }
        Repeater { model: page.shownDiscovered; delegate: DeviceRow { pg: page } }
        ActionButton {
            readonly property int count: page.discovered.length - page.namedDiscovered.length
            visible: count > 0
            icon: page.showUnnamed ? "expand_less" : "expand_more"
            text: page.showUnnamed ? "Hide unnamed devices" : `Show unnamed devices (${count})`
            onClicked: page.showUnnamed = !page.showUnnamed
        }
        Item { width: 1; height: Theme.s(8) }
    }

    // ---------- ajustes de un emparejado ----------
    Modal {
        id: settingsModal
        readonly property BluetoothDevice d: page.selected
        readonly property int level: page.battery(d)
        readonly property string kind: d?.icon ?? ""
        readonly property string address: (d?.address ?? "").toUpperCase()
        readonly property real fixedVolume: Audio.bluetoothDefaultVolume(address)
        icon: page.typeIcon(kind)
        title: d?.name ?? ""
        subtitle: d ? page.statusLine(d) : ""
        onClosed: { page.selected = null; page.confirmForget = ""; }

        // Alias: nombre propio en este equipo (lo guarda BlueZ); vacío vuelve al del dispositivo
        SettingRow { divider: false; icon: "edit"; label: "Name on this computer"
            description: "Helps tell apart devices with the same name, like two controllers. The device itself isn't changed."
            Row {
                spacing: Theme.s(6)
                TextBox { id: aliasField; width: Theme.s(180); placeholder: settingsModal.d?.deviceName ?? ""
                    onAccepted: if (settingsModal.d) settingsModal.d.name = text.trim() }
                ActionButton { icon: "save"; primary: true; enabled: aliasField.text.trim() !== (settingsModal.d?.name ?? "")
                    onClicked: settingsModal.d.name = aliasField.text.trim() }
                ActionButton { visible: (settingsModal.d?.name ?? "") !== (settingsModal.d?.deviceName ?? ""); icon: "undo"
                    tooltip: `Use "${settingsModal.d?.deviceName ?? ""}"`
                    onClicked: { settingsModal.d.name = ""; aliasField.text = settingsModal.d.deviceName; } }
            }
        }
        Column {
            width: parent.width
            spacing: Theme.s(6)
            topPadding: Theme.s(4); bottomPadding: Theme.s(6)
            Label { text: "INFORMATION"; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8); color: Theme.textDim; bottomPadding: Theme.s(2) }
            Detail { label: "Type"; value: page.typeName(settingsModal.kind) }
            Detail { label: "Battery"; value: settingsModal.level >= 0 ? `${settingsModal.level}%` : "" }
            Detail { label: "Device name"; value: settingsModal.d?.deviceName ?? "" }
            Detail { label: "MAC address"; value: settingsModal.d?.address ?? "" }
            Detail { label: "Pairing"; value: settingsModal.d?.bonded ? "Bonded (keys saved, reconnects without asking)" : "Paired" }
        }
        Column {
            width: parent.width
            SettingRow { icon: "autorenew"; label: "Connect automatically"; description: "Trusted: it can connect on its own when turned on, without asking"
                Switch { checked: settingsModal.d?.trusted ?? false; onToggled: settingsModal.d.trusted = !settingsModal.d.trusted } }
            SettingRow { visible: settingsModal.kind.startsWith("input"); icon: "bedtime"; label: "Can wake the computer from sleep"
                Switch { checked: settingsModal.d?.wakeAllowed ?? false; onToggled: settingsModal.d.wakeAllowed = !settingsModal.d.wakeAllowed } }
            SettingRow { icon: "block"; label: "Block"; description: "Refuse its connections"
                Switch { checked: settingsModal.d?.blocked ?? false; onToggled: settingsModal.d.blocked = !settingsModal.d.blocked } }
            // Audífonos/parlantes: volumen fijo con el que arrancan al conectarse (lo aplica services/Audio.qml)
            SettingRow { visible: settingsModal.kind.startsWith("audio"); icon: "volume_up"; label: "Start at a fixed volume"; description: "Applied each time it connects"
                Switch {
                    checked: settingsModal.fixedVolume >= 0
                    onToggled: {
                        const current = Audio.bluetoothAddress(Audio.sink) === settingsModal.address ? Audio.volume : 0.4;
                        Audio.setBluetoothDefaultVolume(settingsModal.address, checked ? -1 : Math.round(current * 100) / 100);
                    }
                } }
            SettingRow { visible: settingsModal.kind.startsWith("audio") && settingsModal.fixedVolume >= 0; label: "Volume"
                ValueSlider { value: Math.max(0, settingsModal.fixedVolume); to: 1; stepSize: 0.01; suffix: "%"; displayFactor: 100
                    onMoved: v => Audio.setBluetoothDefaultVolume(settingsModal.address, Math.round(v * 100) / 100) } }
        }
        Item {
            width: parent.width; height: Theme.s(48)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.s(6)
                ActionButton {
                    readonly property bool confirming: page.confirmForget === settingsModal.d?.address
                    icon: confirming ? "warning" : "delete"; text: confirming ? "Forget it?" : "Forget"
                    onClicked: page.forget(settingsModal.d)
                }
                ActionButton { visible: settingsModal.kind.startsWith("audio"); icon: "volume_up"; text: "Sound settings"
                    onClicked: { settingsModal.close(); GlobalState.openSettings("sound"); } }
            }
            ActionButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                readonly property bool busy: settingsModal.d?.state === BluetoothDeviceState.Connecting || settingsModal.d?.state === BluetoothDeviceState.Disconnecting
                icon: settingsModal.d?.connected ? "link_off" : "link"; text: settingsModal.d?.connected ? "Disconnect" : "Connect"
                primary: !(settingsModal.d?.connected ?? false); spinning: busy
                enabled: !busy && !(settingsModal.d?.blocked ?? false)
                onClicked: settingsModal.d.connected ? settingsModal.d.disconnect() : settingsModal.d.connect()
            }
        }
    }

    // ---------- emparejar: código a confirmar o escribir (lo pide el agente) ----------
    Modal {
        id: pairModal
        readonly property var req: page.request
        readonly property string event: req?.event ?? ""
        readonly property string deviceName: page.deviceByAddress(req?.address)?.name ?? (req?.address ?? "")
        readonly property bool needsInput: event === "pin" || event === "passkey"
        cardWidth: Theme.s(440)
        icon: "bluetooth"
        title: `Pair with ${deviceName}`
        onOpenChanged: if (open) { codeField.text = event === "pin" ? "0000" : ""; if (needsInput) codeField.input.forceActiveFocus(); }
        // Cerrar sin responder = rechazar
        onClosed: if (page.request) page.answer("no")

        Label {
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Theme.text
            text: ({ confirm: "Check that this code is shown on %1:", authorize: "%1 wants to pair with this computer.",
                     pin: "Enter the PIN for %1 (many devices use 0000).", passkey: "Enter the code shown on %1.",
                     display: "Type this code on %1 and press Enter:" })[pairModal.event]?.replace("%1", pairModal.deviceName) ?? ""
        }
        Label {
            visible: pairModal.event === "confirm" || pairModal.event === "display"
            anchors.horizontalCenter: parent.horizontalCenter
            text: (pairModal.req?.passkey ?? "").replace(/(\d{3})(\d{3})/, "$1 $2")
            color: Theme.textHi; font.pixelSize: Theme.s(30); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(4)
        }
        TextBox { id: codeField; visible: pairModal.needsInput; width: parent.width; placeholder: pairModal.event === "pin" ? "PIN" : "Code"
            onAccepted: if (text.trim() !== "") page.answer(text.trim()) }
        Item {
            width: parent.width; height: Theme.s(44)
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(6)
                ActionButton { icon: "close"; text: "Cancel"
                    onClicked: {
                        if (pairModal.event === "display") { page.pairingDevice?.cancelPair(); page.request = null; pairModal.open = false; }
                        else page.answer("no");
                    } }
                ActionButton { visible: pairModal.event !== "display"; icon: "check"; text: pairModal.event === "authorize" ? "Allow" : "Pair"; primary: true
                    enabled: !pairModal.needsInput || codeField.text.trim() !== ""
                    onClicked: page.answer(pairModal.needsInput ? codeField.text.trim() : "yes") }
            }
        }
    }
}
