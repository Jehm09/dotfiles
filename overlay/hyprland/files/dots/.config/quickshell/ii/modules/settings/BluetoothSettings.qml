pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * Pestaña Bluetooth de Settings → Network, al estilo de Windows: conectados arriba, emparejados con
 * Conectar / Olvidar, y los encontrados en la búsqueda para emparejar. "Settings" de un emparejado abre una
 * ventana con alias (dos controles iguales se distinguen), batería, MAC, confianza, despertar y bloqueo.
 * Mientras está a la vista corre el agente de emparejamiento (scripts/bluetooth/bt_agent.py), que pasa
 * acá los códigos a confirmar.
 */
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: 30

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter?.enabled ?? false
    readonly property bool scanning: adapter?.discovering ?? false
    readonly property var devices: adapter?.devices.values ?? []
    readonly property var connectedDevices: devices.filter(d => d.connected).sort(BluetoothStatus.sortFunction)
    readonly property var pairedDevices: devices.filter(d => d.paired && !d.connected).sort(BluetoothStatus.sortFunction)
    readonly property var discovered: devices.filter(d => !d.paired && !d.connected)
    readonly property var namedDiscovered: discovered.filter(d => !root.unnamed(d)).sort(BluetoothStatus.sortFunction)
    readonly property var shownDiscovered: root.showUnnamed ? [...namedDiscovered, ...discovered.filter(d => root.unnamed(d))] : namedDiscovered

    property bool showUnnamed: false
    property BluetoothDevice selected: null       // dispositivo en la ventana de ajustes
    property BluetoothDevice pairingDevice: null  // emparejando ahora
    property string confirmForget: ""             // dirección a la que se le pidió confirmar "Olvidar"
    property string error: ""
    property var request: null                    // pedido del agente: {id, event, address, passkey}

    function unnamed(device) {
        return !device.deviceName || /^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/.test(device.name);
    }

    function deviceByAddress(address) {
        return root.devices.find(d => d.address.toUpperCase() === (address ?? "").toUpperCase()) ?? null;
    }

    function typeName(icon) {
        const types = {
            "audio-headset": Translation.tr("Headset"), "audio-headphones": Translation.tr("Headphones"),
            "audio-card": Translation.tr("Speaker"), "input-gaming": Translation.tr("Game controller"),
            "input-keyboard": Translation.tr("Keyboard"), "input-mouse": Translation.tr("Mouse"),
            "input-tablet": Translation.tr("Drawing tablet"), "phone": Translation.tr("Phone"),
            "computer": Translation.tr("Computer"), "video-display": Translation.tr("TV / display"),
            "printer": Translation.tr("Printer"), "camera-photo": Translation.tr("Camera"),
            "camera-video": Translation.tr("Camera"), "modem": Translation.tr("Modem"),
            "network-wireless": Translation.tr("Network device")
        };
        return types[icon] ?? Translation.tr("Device");
    }

    // Batería: la que informa BlueZ; si no (los DualSense la dan por el kernel), la de UPower por su MAC.
    function battery(device) {
        if (!device) return -1;
        if (device.batteryAvailable) return Math.round(device.battery * 100);
        const address = device.address.toLowerCase();
        const upower = UPower.devices.values.find(u => (u.nativePath ?? "").toLowerCase().includes(address));
        return upower && upower.isPresent ? Math.round(upower.percentage * 100) : -1;
    }

    // En la tarjeta de "Connected devices" no se repite "Connected".
    function statusLine(device, connectedSection) {
        const level = root.battery(device);
        const state = device.state === BluetoothDeviceState.Connecting ? Translation.tr("Connecting…")
            : device.state === BluetoothDeviceState.Disconnecting ? Translation.tr("Disconnecting…")
            : device.connected ? (connectedSection ? "" : Translation.tr("Connected"))
            : device.paired ? Translation.tr("Not connected") : "";
        return [root.typeName(device.icon), state, level >= 0 ? Translation.tr("Battery %1%").arg(level) : ""].filter(x => x).join(" · ");
    }

    function startScan() {
        if (!root.adapter || !root.powered) return;
        root.adapter.discovering = true;
        scanStop.restart();
    }

    function pair(device) {
        root.error = "";
        root.pairingDevice = device;
        device.pair();
    }

    function forget(device) {
        if (root.confirmForget !== device.address) {
            root.confirmForget = device.address;
            return;
        }
        root.confirmForget = "";
        if (root.selected === device) settingsPopup.close();
        device.forget();
    }

    function openSettings(device) {
        root.confirmForget = "";
        root.selected = device;
        aliasField.text = device.name;
        settingsPopup.open();
    }

    function answer(reply) {
        if (root.request) agent.write(`${root.request.id} ${reply}\n`);
        root.request = null;
        pairPopup.close();
    }

    // Busca solo mientras la pestaña está a la vista, y se detiene sola (la búsqueda gasta batería y radio).
    onVisibleChanged: {
        if (visible) root.startScan();
        else if (root.scanning) root.adapter.discovering = false;
    }
    onPoweredChanged: if (powered && visible) root.startScan()
    Component.onCompleted: if (visible) root.startScan()
    Component.onDestruction: if (root.scanning) root.adapter.discovering = false

    Timer {
        id: scanStop
        interval: 30000
        onTriggered: if (root.scanning) root.adapter.discovering = false
    }

    // Agente de emparejamiento: confirma códigos con la persona en vez de fallar.
    Process {
        id: agent
        running: root.visible && root.powered
        stdinEnabled: true
        command: ["python3", Quickshell.shellPath("scripts/bluetooth/bt_agent.py")]
        stdout: SplitParser {
            onRead: line => {
                let ev;
                try {
                    ev = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (ev.event === "cancel") {
                    root.request = null;
                    pairPopup.close();
                } else if (ev.event === "error") {
                    root.error = Translation.tr("Pairing helper failed: %1").arg(ev.message);
                } else if (ev.event !== "ready") {
                    root.request = ev;
                    pairPopup.open();
                }
            }
        }
    }

    // Al terminar de emparejar: confiar (para que se reconecte solo, p. ej. un control con el botón PS) y conectar.
    Connections {
        target: root.pairingDevice
        function onPairedChanged() {
            const device = root.pairingDevice;
            if (!device?.paired) return;
            device.trusted = true;
            device.connect();
            root.pairingDevice = null;
            root.request = null;
            pairPopup.close();
        }
        function onPairingChanged() {
            if (!root.pairingDevice?.pairing) pairCheck.restart();
        }
    }
    Timer {
        id: pairCheck
        interval: 1500
        onTriggered: {
            const device = root.pairingDevice;
            if (!device || device.paired || device.pairing) return;
            root.error = Translation.tr("Couldn't pair with %1. Put it in pairing mode and try again.").arg(device.name);
            root.pairingDevice = null;
            root.request = null;
            pairPopup.close();
        }
    }

    NoticeBox {
        visible: root.error !== ""
        Layout.fillWidth: true
        materialIcon: "error"
        text: root.error
    }

    // --- Bluetooth: encendido y visibilidad -----------------------------------------------------------------
    ContentSection {
        icon: "bluetooth"
        title: Translation.tr("Bluetooth")

        StyledText {
            visible: !root.adapter
            color: Appearance.colors.colSubtext
            text: Translation.tr("No Bluetooth adapter found")
        }
        ConfigSwitch {
            visible: !!root.adapter
            buttonIcon: root.powered ? "bluetooth" : "bluetooth_disabled"
            text: Translation.tr("Bluetooth")
            checked: root.powered
            onCheckedChanged: if (root.adapter && checked !== root.powered) root.adapter.enabled = checked
        }
        ConfigSwitch {
            visible: root.powered
            buttonIcon: "visibility"
            text: Translation.tr("Visible to other devices")
            checked: root.adapter?.discoverable ?? false
            onCheckedChanged: if (root.adapter && checked !== root.adapter.discoverable) root.adapter.discoverable = checked
            StyledToolTip {
                text: Translation.tr("Lets a phone or another computer find this one (as \"%1\") to pair. Turns off on its own after a few minutes.").arg(root.adapter?.name ?? "")
            }
        }
    }

    // --- Conectados -------------------------------------------------------------------------------------
    ContentSection {
        visible: root.powered
        icon: "bluetooth_connected"
        title: Translation.tr("Connected devices")

        StyledText {
            visible: root.connectedDevices.length === 0
            color: Appearance.colors.colSubtext
            text: Translation.tr("No devices connected")
        }
        Repeater {
            model: root.connectedDevices
            delegate: DeviceCard {}
        }
    }

    // --- Emparejados sin conectar ------------------------------------------------------------------------
    ContentSection {
        visible: root.powered
        icon: "devices_other"
        title: Translation.tr("Paired devices")

        StyledText {
            visible: root.pairedDevices.length === 0
            color: Appearance.colors.colSubtext
            text: root.connectedDevices.length > 0 ? Translation.tr("All paired devices are connected") : Translation.tr("No paired devices")
        }
        Repeater {
            model: root.pairedDevices
            delegate: DeviceRow {}
        }
    }

    // --- Encontrados en la búsqueda -----------------------------------------------------------------------
    ContentSection {
        visible: root.powered
        icon: "bluetooth_searching"
        title: Translation.tr("Available devices")
        headerActions: RippleButtonWithIcon {
            materialIcon: "refresh"
            mainText: root.scanning ? Translation.tr("Searching…") : Translation.tr("Search again")
            spinning: root.scanning
            onClicked: root.startScan()
        }

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
            text: Translation.tr("Put the device in pairing mode so it shows up here (a PS5 controller: hold Create + PS until the light blinks).")
        }
        StyledText {
            visible: root.shownDiscovered.length === 0
            color: Appearance.colors.colSubtext
            text: root.scanning ? Translation.tr("Searching…") : Translation.tr("No new devices found")
        }
        Repeater {
            model: root.shownDiscovered
            delegate: DeviceRow {}
        }
        RippleButtonWithIcon {
            readonly property int count: root.discovered.length - root.namedDiscovered.length
            visible: count > 0
            materialIcon: root.showUnnamed ? "expand_less" : "expand_more"
            mainText: root.showUnnamed ? Translation.tr("Hide unnamed devices") : Translation.tr("Show unnamed devices (%1)").arg(count)
            onClicked: root.showUnnamed = !root.showUnnamed
        }
    }

    // --- Componentes -------------------------------------------------------------------------------------

    component DeviceIcon: Rectangle {
        property BluetoothDevice device
        property bool highlighted: false
        implicitWidth: 44
        implicitHeight: 44
        radius: 22
        color: highlighted ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2
        MaterialSymbol {
            anchors.centerIn: parent
            text: Icons.getBluetoothDeviceMaterialSymbol(parent.device?.icon ?? "")
            fill: 1
            iconSize: Appearance.font.pixelSize.huge
            color: parent.highlighted ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
        }
    }

    component IconButton: RippleButton {
        property string symbol
        property string tip
        implicitWidth: 36
        implicitHeight: 36
        buttonRadius: Appearance.rounding.full
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: parent.symbol
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnLayer1
        }
        StyledToolTip {
            text: parent.tip
        }
    }

    component ForgetButton: RippleButtonWithIcon {
        property BluetoothDevice device
        readonly property bool confirming: root.confirmForget === device?.address
        materialIcon: confirming ? "warning" : "delete"
        mainText: confirming ? Translation.tr("Forget it?") : Translation.tr("Forget")
        onClicked: root.forget(device)
    }

    component ConnectButton: RippleButtonWithIcon {
        property BluetoothDevice device
        readonly property bool busy: device?.state === BluetoothDeviceState.Connecting || device?.state === BluetoothDeviceState.Disconnecting
        materialIcon: device?.connected ? "link_off" : "link"
        mainText: device?.connected ? Translation.tr("Disconnect") : Translation.tr("Connect")
        spinning: busy
        enabled: !busy
        colBackground: device?.connected ? Appearance.colors.colLayer2 : Appearance.colors.colPrimaryContainer
        onClicked: device.connected ? device.disconnect() : device.connect()
    }

    // Conectado: tarjeta con estado y batería, Settings y Desconectar.
    component DeviceCard: Rectangle {
        id: card
        required property BluetoothDevice modelData
        readonly property int level: root.battery(modelData)
        Layout.fillWidth: true
        implicitHeight: cardRow.implicitHeight + 28
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer2

        RowLayout {
            id: cardRow
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                margins: 14
            }
            spacing: 12
            DeviceIcon {
                device: card.modelData
                highlighted: true
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.modelData.name
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer2
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: card.level >= 0 && card.level < 15 ? Appearance.colors.colError : Appearance.colors.colSubtext
                    text: root.statusLine(card.modelData, true)
                }
            }
            RippleButtonWithIcon {
                materialIcon: "tune"
                mainText: Translation.tr("Settings")
                onClicked: root.openSettings(card.modelData)
            }
            ConnectButton {
                device: card.modelData
            }
        }
    }

    // Emparejado sin conectar: Conectar y Olvidar a la vista; encontrado: Emparejar.
    component DeviceRow: Rectangle {
        id: deviceRow
        required property BluetoothDevice modelData
        readonly property bool paired: modelData.paired
        readonly property bool pairing: modelData.pairing || root.pairingDevice === modelData
        Layout.fillWidth: true
        implicitHeight: rowLayout.implicitHeight + 16
        radius: Appearance.rounding.normal
        color: rowHover.hovered ? Appearance.colors.colLayer1Hover : "transparent"
        HoverHandler {
            id: rowHover
        }

        RowLayout {
            id: rowLayout
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 8
                rightMargin: 8
            }
            spacing: 12
            DeviceIcon {
                device: deviceRow.modelData
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: deviceRow.modelData.name
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    text: deviceRow.pairing ? Translation.tr("Pairing…") : root.statusLine(deviceRow.modelData)
                }
            }
            IconButton {
                visible: deviceRow.paired
                symbol: "tune"
                tip: Translation.tr("Settings")
                onClicked: root.openSettings(deviceRow.modelData)
            }
            ForgetButton {
                visible: deviceRow.paired
                device: deviceRow.modelData
            }
            ConnectButton {
                visible: deviceRow.paired
                device: deviceRow.modelData
            }
            RippleButtonWithIcon {
                visible: !deviceRow.paired
                materialIcon: "add_link"
                mainText: deviceRow.pairing ? Translation.tr("Pairing…") : Translation.tr("Pair")
                spinning: deviceRow.pairing
                enabled: !deviceRow.pairing && root.pairingDevice === null
                colBackground: Appearance.colors.colPrimaryContainer
                onClicked: root.pair(deviceRow.modelData)
            }
        }
    }

    component DetailRow: RowLayout {
        property string label
        property string value
        visible: value !== ""
        Layout.fillWidth: true
        spacing: 10
        StyledText {
            Layout.minimumWidth: 110
            text: parent.label
            color: Appearance.colors.colSubtext
        }
        StyledText {
            Layout.fillWidth: true
            text: parent.value
            color: Appearance.m3colors.m3onSurface
            wrapMode: Text.WrapAnywhere
        }
    }

    component PopupFrame: Popup {
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        dim: true
        padding: 20
        Overlay.modal: Rectangle {
            color: ColorUtils.transparentize("#000000", 0.45)
        }
        background: Rectangle {
            radius: Appearance.rounding.large
            color: Appearance.m3colors.m3surfaceContainerHigh
        }
    }

    // --- Ajustes de un dispositivo emparejado -------------------------------------------------------------
    PopupFrame {
        id: settingsPopup
        readonly property BluetoothDevice device: root.selected
        readonly property int level: root.battery(device)
        readonly property string kind: device?.icon ?? ""
        width: Math.min(560, parent.width - 80)
        height: Math.min(settingsColumn.implicitHeight + 40, parent.height - 80)
        onClosed: {
            root.selected = null;
            root.confirmForget = "";
        }

        contentItem: StyledFlickable {
            id: settingsFlick
            contentHeight: settingsColumn.implicitHeight
            clip: true
            ColumnLayout {
                id: settingsColumn
                width: settingsFlick.width
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    DeviceIcon {
                        device: settingsPopup.device
                        highlighted: settingsPopup.device?.connected ?? false
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: settingsPopup.device?.name ?? ""
                            font.pixelSize: Appearance.font.pixelSize.title
                            color: Appearance.m3colors.m3onSurface
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            color: Appearance.colors.colSubtext
                            text: settingsPopup.device ? root.statusLine(settingsPopup.device) : ""
                        }
                    }
                    IconButton {
                        symbol: "close"
                        tip: Translation.tr("Close")
                        onClicked: settingsPopup.close()
                    }
                }

                // Alias: nombre propio en este equipo (BlueZ lo guarda); vacío vuelve al del dispositivo.
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    ContentSubsectionLabel {
                        text: Translation.tr("Name on this computer")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        MaterialTextField {
                            id: aliasField
                            Layout.fillWidth: true
                            placeholderText: settingsPopup.device?.deviceName ?? ""
                            onAccepted: if (settingsPopup.device) settingsPopup.device.name = text.trim()
                        }
                        RippleButtonWithIcon {
                            materialIcon: "save"
                            mainText: Translation.tr("Save")
                            colBackground: Appearance.colors.colPrimaryContainer
                            enabled: aliasField.text.trim() !== (settingsPopup.device?.name ?? "")
                            onClicked: settingsPopup.device.name = aliasField.text.trim()
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            text: Translation.tr("Helps tell apart devices with the same name, like two controllers. The device itself is not changed.")
                        }
                        RippleButtonWithIcon {
                            visible: (settingsPopup.device?.name ?? "") !== (settingsPopup.device?.deviceName ?? "")
                            materialIcon: "undo"
                            mainText: Translation.tr("Use \"%1\"").arg(settingsPopup.device?.deviceName ?? "")
                            onClicked: {
                                settingsPopup.device.name = "";
                                aliasField.text = settingsPopup.device.deviceName;
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    ContentSubsectionLabel {
                        text: Translation.tr("Information")
                    }
                    DetailRow { label: Translation.tr("Type"); value: root.typeName(settingsPopup.kind) }
                    DetailRow { label: Translation.tr("Battery"); value: settingsPopup.level >= 0 ? `${settingsPopup.level}%` : "" }
                    DetailRow { label: Translation.tr("Device name"); value: settingsPopup.device?.deviceName ?? "" }
                    DetailRow { label: Translation.tr("MAC address"); value: settingsPopup.device?.address ?? "" }
                    DetailRow {
                        label: Translation.tr("Pairing")
                        value: settingsPopup.device?.bonded ? Translation.tr("Bonded (keys saved, reconnects without asking)") : Translation.tr("Paired")
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    ConfigSwitch {
                        buttonIcon: "autorenew"
                        text: Translation.tr("Connect automatically")
                        checked: settingsPopup.device?.trusted ?? false
                        onCheckedChanged: if (settingsPopup.device && checked !== settingsPopup.device.trusted) settingsPopup.device.trusted = checked
                        StyledToolTip {
                            text: Translation.tr("Trusted: it can connect on its own when turned on, without asking")
                        }
                    }
                    ConfigSwitch {
                        visible: settingsPopup.kind.startsWith("input")
                        buttonIcon: "bedtime"
                        text: Translation.tr("Can wake the computer from sleep")
                        checked: settingsPopup.device?.wakeAllowed ?? false
                        onCheckedChanged: if (settingsPopup.device && checked !== settingsPopup.device.wakeAllowed) settingsPopup.device.wakeAllowed = checked
                    }
                    ConfigSwitch {
                        buttonIcon: "block"
                        text: Translation.tr("Block (refuse its connections)")
                        checked: settingsPopup.device?.blocked ?? false
                        onCheckedChanged: if (settingsPopup.device && checked !== settingsPopup.device.blocked) settingsPopup.device.blocked = checked
                    }
                }

                // Audífonos/parlantes: volumen fijo con el que arrancan al conectarse (lo aplica services/Audio.qml).
                ColumnLayout {
                    id: defaultVolumeSection
                    visible: settingsPopup.kind.startsWith("audio")
                    readonly property string address: (settingsPopup.device?.address ?? "").toUpperCase()
                    readonly property real volume: Audio.bluetoothDefaultVolume(address)
                    Layout.fillWidth: true
                    spacing: 2
                    ConfigSwitch {
                        buttonIcon: "volume_up"
                        text: Translation.tr("Start at a fixed volume when it connects")
                        checked: defaultVolumeSection.volume >= 0
                        onCheckedChanged: {
                            if (checked === (defaultVolumeSection.volume >= 0)) return;
                            const current = Audio.bluetoothAddress(Audio.sink) === defaultVolumeSection.address ? Audio.value : 0.4;
                            Audio.setBluetoothDefaultVolume(defaultVolumeSection.address, checked ? Math.round(current * 100) / 100 : -1);
                        }
                    }
                    ConfigSlider {
                        visible: defaultVolumeSection.volume >= 0
                        buttonIcon: "tune"
                        text: Translation.tr("Volume")
                        from: 0
                        to: 1
                        stepSize: 0.01
                        value: Math.max(0, defaultVolumeSection.volume)
                        onValueChanged: {
                            const volume = Math.round(value * 100) / 100;
                            if (defaultVolumeSection.volume >= 0 && Math.abs(volume - defaultVolumeSection.volume) > 0.001)
                                Audio.setBluetoothDefaultVolume(defaultVolumeSection.address, volume);
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ForgetButton {
                        device: settingsPopup.device
                    }
                    RippleButtonWithIcon {
                        visible: settingsPopup.kind.startsWith("audio")
                        materialIcon: "volume_up"
                        mainText: Translation.tr("Sound settings")
                        onClicked: {
                            settingsPopup.close();
                            QsLaunch.openSettings("SoundConfig#output");
                        }
                    }
                    Item { Layout.fillWidth: true }
                    ConnectButton {
                        device: settingsPopup.device
                        enabled: !busy && !(settingsPopup.device?.blocked ?? false)
                    }
                }
            }
        }
    }

    // --- Emparejar: código a confirmar o escribir (lo pide el agente) -----------------------------------
    PopupFrame {
        id: pairPopup
        readonly property var req: root.request
        readonly property string event: req?.event ?? ""
        readonly property string deviceName: root.deviceByAddress(req?.address)?.name ?? (req?.address ?? "")
        readonly property bool needsInput: event === "pin" || event === "passkey"
        width: Math.min(440, parent.width - 80)
        closePolicy: Popup.NoAutoClose
        onOpened: {
            codeField.text = pairPopup.event === "pin" ? "0000" : "";
            if (pairPopup.needsInput) codeField.forceActiveFocus();
        }

        contentItem: ColumnLayout {
            spacing: 14
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: Translation.tr("Pair with %1").arg(pairPopup.deviceName)
                font.pixelSize: Appearance.font.pixelSize.title
                color: Appearance.m3colors.m3onSurface
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Appearance.colors.colOnSurfaceVariant
                text: ({
                    confirm: Translation.tr("Check that this code is shown on %1:"),
                    authorize: Translation.tr("%1 wants to pair with this computer."),
                    pin: Translation.tr("Enter the PIN for %1 (many devices use 0000)."),
                    passkey: Translation.tr("Enter the code shown on %1."),
                    display: Translation.tr("Type this code on %1 and press Enter:")
                })[pairPopup.event]?.arg(pairPopup.deviceName) ?? ""
            }
            StyledText {
                visible: pairPopup.event === "confirm" || pairPopup.event === "display"
                Layout.alignment: Qt.AlignHCenter
                text: (pairPopup.req?.passkey ?? "").replace(/(\d{3})(\d{3})/, "$1 $2")
                font.pixelSize: Appearance.font.pixelSize.hugeass * 1.6
                font.weight: Font.Medium
                font.letterSpacing: 4
                color: Appearance.colors.colPrimary
            }
            MaterialTextField {
                id: codeField
                visible: pairPopup.needsInput
                Layout.fillWidth: true
                placeholderText: pairPopup.event === "pin" ? Translation.tr("PIN") : Translation.tr("Code")
                inputMethodHints: Qt.ImhDigitsOnly
                onAccepted: if (text.trim() !== "") root.answer(text.trim())
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8
                RippleButtonWithIcon {
                    materialIcon: "close"
                    mainText: Translation.tr("Cancel")
                    onClicked: {
                        if (pairPopup.event === "display") {
                            root.pairingDevice?.cancelPair();
                            root.request = null;
                            pairPopup.close();
                        } else {
                            root.answer("no");
                        }
                    }
                }
                RippleButtonWithIcon {
                    visible: pairPopup.event !== "display"
                    materialIcon: "check"
                    mainText: pairPopup.event === "authorize" ? Translation.tr("Allow") : Translation.tr("Pair")
                    colBackground: Appearance.colors.colPrimaryContainer
                    enabled: !pairPopup.needsInput || codeField.text.trim() !== ""
                    onClicked: root.answer(pairPopup.needsInput ? codeField.text.trim() : "yes")
                }
            }
        }
    }
}
