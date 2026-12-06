pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick.Controls

/**
 * Red: dos pestañas, Internet y Bluetooth (BluetoothSettings.qml).
 * Internet es lo que hacía la configuración de red de KDE (plasma-nm), sin KDE: conexión actual con sus
 * detalles; Wi-Fi (redes al alcance, conectar, red oculta, redes guardadas); Ethernet; VPN y Tailscale.
 * "Settings" de una conexión activa abre su edición: conectar solo, contraseña, IP/DNS y avanzado (IPv6,
 * MTU, MAC privada, medida). Todo va por scripts/network/nm.py (nmcli).
 * Se abre también desde "Details" de los diálogos Wi-Fi y Bluetooth del sidebar ("NetworkConfig#bluetooth").
 */
ContentPage {
    id: page
    forceWidth: true

    readonly property string script: Quickshell.shellPath("scripts/network/nm.py")
    property var data: ({ connections: [], active: [], tailscale: {}, wifiEnabled: true })
    property var networks: []
    property bool loaded: false
    property bool showVirtual: false
    property bool showAllNetworks: false
    readonly property int networksShown: 6
    property string selected: ""      // conexión guardada desplegada (uuid)
    property var settings: ({})
    property string joining: ""       // red al alcance desplegada para escribir la contraseña (ssid)
    property bool addingHidden: false
    property string confirmForget: ""
    property string busy: ""          // acción en curso, p. ej. "up:<uuid>"
    property string error: ""
    property int tab: 0               // 0 = Internet, 1 = Bluetooth
    readonly property bool internet: tab === 0
    // Al hacer clic la barra rompe su enlace con tab: se sincroniza a mano (también al cambiar desde la búsqueda).
    onTabChanged: if (tabBar.currentIndex !== tab) tabBar.currentIndex = tab
    onInternetChanged: if (internet) page.refresh(false)
    // Solo el refresco pedido con el botón muestra el giro (el automático de cada 5 s no).
    property bool wifiManualRefresh: false
    property bool vpnManualRefresh: false

    readonly property var wiredConnections: data.connections.filter(c => !c.virtual && c.type === "ethernet")
    // Guardadas que no están al alcance ahora (las que sí, salen en la lista de redes con su botón).
    readonly property var savedWifiOutOfRange: data.connections.filter(c => c.type === "wifi"
        && !page.networks.some(n => n.saved === c.uuid))
    readonly property var vpnConnections: data.connections.filter(c => ["vpn", "wireguard"].includes(c.type))
    readonly property var virtualConnections: data.connections.filter(c => c.virtual)
    readonly property bool wifiRefreshing: scanProc.running
    readonly property bool vpnRefreshing: listProc.running
    onWifiRefreshingChanged: if (!wifiRefreshing) page.wifiManualRefresh = false
    onVpnRefreshingChanged: if (!vpnRefreshing) page.vpnManualRefresh = false

    // Pestañas para SettingsContent: busca en qué pestaña está un ajuste (búsqueda, "Página#ajuste").
    readonly property var tabContainers: [internetTab, bluetoothTab]
    // "NetworkConfig#internet" / "#bluetooth" (Details de los diálogos del sidebar): abre esa pestaña.
    function scrollToSection(name) {
        const index = ["internet", "bluetooth"].indexOf(name.toLowerCase());
        if (index < 0) return false;
        page.tab = index;
        page.contentY = 0;
        return true;
    }

    function refresh(rescan) {
        if (!listProc.running) listProc.running = true;
        if (!scanProc.running && page.data.wifiEnabled) {
            scanProc.command = ["python3", page.script, "scan", ...(rescan ? ["--rescan"] : [])];
            scanProc.running = true;
        }
    }

    function act(key, args, env) {
        page.busy = key;
        page.error = "";
        actionProc.environment = env ?? {};
        actionProc.command = ["python3", page.script, ...args];
        actionProc.running = true;
    }

    function select(uuid) {
        page.confirmForget = "";
        if (page.selected === uuid) {
            page.selected = "";
            return;
        }
        page.selected = uuid;
        page.settings = {};
        showProc.command = ["python3", page.script, "show", uuid];
        showProc.running = true;
        settingsPopup.open();
    }

    function connectionOf(uuid) {
        return page.data.connections.find(c => c.uuid === uuid);
    }

    function typeIcon(type, active) {
        if (type === "wifi") return active ? "wifi" : "wifi_off";
        if (type === "ethernet") return "lan";
        if (type === "vpn" || type === "wireguard") return "vpn_key";
        if (type === "bridge") return "device_hub";
        return "settings_ethernet";
    }

    function typeName(type) {
        return ({ wifi: "Wi-Fi", ethernet: "Ethernet", vpn: "VPN", wireguard: "WireGuard", bridge: Translation.tr("Bridge"),
                  loopback: "Loopback" })[type] ?? type;
    }

    // Calidad de señal en palabras (la calcula nm.py por dBm, como los routers).
    function qualityLabel(quality) {
        return ({ excellent: Translation.tr("Excellent"), good: Translation.tr("Good"), fair: Translation.tr("Fair"),
                  weak: Translation.tr("Weak") })[quality] ?? "";
    }

    function lastUsed(seconds) {
        if (!seconds) return Translation.tr("never used");
        const days = Math.floor((Date.now() / 1000 - seconds) / 86400);
        if (days < 1) return Translation.tr("used today");
        if (days === 1) return Translation.tr("used yesterday");
        return Translation.tr("used %1 days ago").arg(days);
    }

    Component.onCompleted: page.refresh(true)

    // Refleja cambios hechos desde fuera (sidebar, la app de Proton VPN, un cable) mientras está abierta.
    Timer {
        running: page.internet
        repeat: true
        interval: 5000
        onTriggered: page.refresh(false)
    }

    Process {
        id: listProc
        command: ["python3", page.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (result.ok) {
                        page.data = result;
                        page.loaded = true;
                    } else {
                        page.error = result.error;
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: scanProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (result.ok) page.networks = result.networks;
                } catch (e) {}
            }
        }
    }

    Process {
        id: showProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (result.ok && result.uuid === page.selected) page.settings = result.settings;
                } catch (e) {}
            }
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (!result.ok) {
                        page.error = result.error;
                    } else if (page.busy.startsWith("join:") || page.busy === "hidden") {
                        page.joining = "";
                        page.addingHidden = false;
                    } else if (page.busy.startsWith("save:") || page.busy.startsWith("delete:")) {
                        settingsPopup.close();
                    }
                } catch (e) {}
            }
        }
        onExited: {
            if (page.busy.startsWith("delete:")) page.selected = "";
            page.busy = "";
            page.refresh(false);
            if (page.selected) {
                showProc.command = ["python3", page.script, "show", page.selected];
                showProc.running = true;
            }
        }
    }

    // --- Pestañas: Internet / Bluetooth ------------------------------------------------------------------
    SecondaryTabBar {
        id: tabBar
        currentIndex: page.tab
        onCurrentIndexChanged: page.tab = currentIndex
        SecondaryTabButton {
            buttonIcon: "language"
            buttonText: Translation.tr("Internet")
        }
        SecondaryTabButton {
            buttonIcon: "bluetooth"
            buttonText: Translation.tr("Bluetooth")
        }
    }

    BluetoothSettings {
        id: bluetoothTab
        visible: page.tab === 1
    }

    // --- Pestaña Internet ----------------------------------------------------------------------------------
    ColumnLayout {
        id: internetTab
        visible: page.tab === 0
        Layout.fillWidth: true
        spacing: 30

        NoticeBox {
            visible: page.error !== ""
            Layout.fillWidth: true
            materialIcon: "error"
            text: page.error
        }

        // --- Conexión actual ---------------------------------------------------------------------------------
        ContentSection {
            icon: "network_check"
            title: Translation.tr("Connected")

            StyledText {
                visible: page.loaded && page.data.active.length === 0
                color: Appearance.colors.colSubtext
                text: Translation.tr("Not connected")
            }
            MaterialLoadingIndicator {
                visible: !page.loaded
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 40
            }

            Repeater {
                model: page.data.active
                delegate: Rectangle {
                    id: activeCard
                    required property var modelData
                    readonly property var info: modelData
                    readonly property bool wifi: info.type === "wifi"
                    Layout.fillWidth: true
                    implicitHeight: activeColumn.implicitHeight + 28
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.colLayer2

                    ColumnLayout {
                        id: activeColumn
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 14
                        }
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Rectangle {
                                implicitWidth: 44
                                implicitHeight: 44
                                radius: 22
                                color: Appearance.colors.colPrimaryContainer
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: activeCard.wifi ? "wifi" : "lan"
                                    fill: 1
                                    iconSize: Appearance.font.pixelSize.huge
                                    color: Appearance.colors.colOnPrimaryContainer
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: activeCard.wifi ? (activeCard.info.ssid || activeCard.info.connection) : activeCard.info.connection
                                    font.pixelSize: Appearance.font.pixelSize.large
                                    font.weight: Font.Medium
                                    color: Appearance.colors.colOnLayer2
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    color: Appearance.colors.colSubtext
                                    text: activeCard.wifi
                                        ? [activeCard.info.standard || "Wi-Fi", activeCard.info.band,
                                           Translation.tr("Signal %1").arg(page.qualityLabel(activeCard.info.quality).toLowerCase()),
                                           activeCard.info.security].filter(x => x).join(" · ")
                                        : ["Ethernet", activeCard.info.speed, activeCard.info.device].filter(x => x).join(" · ")
                                }
                            }
                            RippleButtonWithIcon {
                                materialIcon: "tune"
                                mainText: Translation.tr("Settings")
                                visible: activeCard.info.uuid !== ""
                                onClicked: page.select(activeCard.info.uuid)
                            }
                            RippleButtonWithIcon {
                                materialIcon: "link_off"
                                mainText: Translation.tr("Disconnect")
                                spinning: page.busy === `down:${activeCard.info.uuid}`
                                enabled: page.busy === "" && activeCard.info.uuid !== ""
                                onClicked: page.act(`down:${activeCard.info.uuid}`, ["down", activeCard.info.uuid])
                            }
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 24
                            rowSpacing: 6
                            DetailRow { label: Translation.tr("IPv4"); value: activeCard.info.ipv4.join(", ") }
                            DetailRow { label: Translation.tr("Gateway"); value: activeCard.info.gateway }
                            DetailRow { label: Translation.tr("DNS"); value: activeCard.info.dns.join(", ") }
                            DetailRow { label: Translation.tr("IPv6"); value: activeCard.info.ipv6.join(", ") }
                            DetailRow { label: Translation.tr("MAC"); value: activeCard.info.mac }
                            DetailRow { label: Translation.tr("MTU"); value: activeCard.info.mtu }
                            // Wi-Fi: intensidad (dBm: cuanto más cerca de 0, mejor), banda y velocidad del enlace.
                            DetailRow {
                                label: Translation.tr("Signal")
                                value: activeCard.wifi
                                    ? [page.qualityLabel(activeCard.info.quality),
                                       activeCard.info.dbm !== undefined ? `${activeCard.info.dbm} dBm` : "",
                                       `${activeCard.info.signal ?? 0}%`].filter(x => x).join(" · ")
                                    : ""
                            }
                            DetailRow {
                                label: Translation.tr("Band")
                                value: activeCard.wifi
                                    ? [activeCard.info.band, Translation.tr("channel %1").arg(activeCard.info.channel), activeCard.info.width ?? ""].filter(x => x).join(" · ")
                                    : ""
                            }
                            DetailRow {
                                label: Translation.tr("Speed")
                                value: activeCard.wifi
                                    ? (activeCard.info.linkSpeed || (activeCard.info.idle ? Translation.tr("Idle, rises while transferring") : ""))
                                    : (activeCard.info.speed ?? "")
                            }
                        }
                    }
                }
            }
        }

        // --- Wi-Fi ----------------------------------------------------------------------------------------------
        ContentSection {
            icon: "wifi"
            title: "Wi-Fi"
            headerActions: RippleButtonWithIcon {
                id: wifiRefresh
                visible: page.data.wifiEnabled
                materialIcon: "refresh"
                mainText: wifiRefresh.iconRotating ? Translation.tr("Searching…") : Translation.tr("Refresh")
                spinning: page.wifiManualRefresh
                onClicked: {
                    page.wifiManualRefresh = true;
                    page.refresh(true);
                }
            }

            ConfigSwitch {
                buttonIcon: page.data.wifiEnabled ? "wifi" : "wifi_off"
                text: Translation.tr("Wi-Fi")
                checked: page.data.wifiEnabled
                // Solo cuando lo cambia el usuario (no cuando llega el estado del refresco).
                onCheckedChanged: {
                    if (checked === page.data.wifiEnabled) return;
                    Quickshell.execDetached(["nmcli", "radio", "wifi", checked ? "on" : "off"]);
                    refreshSoon.restart();
                }
                Timer {
                    id: refreshSoon
                    interval: 2500
                    onTriggered: page.refresh(true)
                }
            }

            ContentSubsection {
                visible: page.data.wifiEnabled
                title: Translation.tr("Available networks")

                StyledText {
                    visible: page.networks.length === 0
                    color: Appearance.colors.colSubtext
                    text: scanProc.running ? Translation.tr("Searching…") : Translation.tr("No networks found")
                }
                // Las de mejor señal primero; el resto detrás de "Show all" para no tapar Ethernet y VPN.
                Repeater {
                    model: page.showAllNetworks ? page.networks : page.networks.slice(0, page.networksShown)
                    delegate: NetworkRow {}
                }
                RippleButtonWithIcon {
                    visible: page.networks.length > page.networksShown
                    materialIcon: page.showAllNetworks ? "expand_less" : "expand_more"
                    mainText: page.showAllNetworks ? Translation.tr("Show fewer") : Translation.tr("Show all (%1)").arg(page.networks.length)
                    onClicked: page.showAllNetworks = !page.showAllNetworks
                }

                // Red oculta: no aparece en la búsqueda, se escribe el nombre a mano.
                RippleButtonWithIcon {
                    visible: !page.addingHidden
                    materialIcon: "add"
                    mainText: Translation.tr("Connect to a hidden network")
                    onClicked: page.addingHidden = true
                }
                Rectangle {
                    visible: page.addingHidden
                    Layout.fillWidth: true
                    implicitHeight: hiddenColumn.implicitHeight + 24
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.colLayer2
                    ColumnLayout {
                        id: hiddenColumn
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 12
                        }
                        spacing: 8
                        StyledText {
                            text: Translation.tr("Hidden network")
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnLayer2
                        }
                        MaterialTextField {
                            id: hiddenSsid
                            Layout.fillWidth: true
                            placeholderText: Translation.tr("Network name (SSID)")
                        }
                        PasswordField {
                            id: hiddenPassword
                            Layout.fillWidth: true
                            placeholder: Translation.tr("Password (empty if the network is open)")
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            spacing: 8
                            RippleButtonWithIcon {
                                materialIcon: "close"
                                mainText: Translation.tr("Cancel")
                                onClicked: page.addingHidden = false
                            }
                            RippleButtonWithIcon {
                                materialIcon: "link"
                                mainText: Translation.tr("Connect")
                                colBackground: Appearance.colors.colPrimaryContainer
                                spinning: page.busy === "hidden"
                                enabled: page.busy === "" && hiddenSsid.text.trim() !== ""
                                onClicked: page.act("hidden", ["connect-wifi", hiddenSsid.text.trim(), "--hidden"],
                                                    { NM_PASSWORD: hiddenPassword.text })
                            }
                        }
                    }
                }
            }

            ContentSubsection {
                visible: page.savedWifiOutOfRange.length > 0
                title: Translation.tr("Saved, not in range")
                Repeater {
                    model: page.savedWifiOutOfRange
                    delegate: ConnectionRow {}
                }
            }
        }

        // --- Ethernet -------------------------------------------------------------------------------------------
        ContentSection {
            icon: "lan"
            title: "Ethernet"

            StyledText {
                visible: page.loaded && page.wiredConnections.length === 0
                color: Appearance.colors.colSubtext
                text: Translation.tr("No wired connections")
            }
            Repeater {
                model: page.wiredConnections
                delegate: ConnectionRow {}
            }
        }

        // --- VPN ---------------------------------------------------------------------------------------------
        ContentSection {
            icon: "vpn_lock"
            title: Translation.tr("VPN")
            headerActions: RippleButtonWithIcon {
                id: vpnRefresh
                materialIcon: "refresh"
                mainText: vpnRefresh.iconRotating ? Translation.tr("Refreshing…") : Translation.tr("Refresh")
                spinning: page.vpnManualRefresh
                onClicked: {
                    page.vpnManualRefresh = true;
                    if (!listProc.running) listProc.running = true;
                }
            }

            // Tailscale: no es una conexión de NetworkManager, se maneja con su CLI.
            Rectangle {
                id: tailscaleCard
                visible: page.data.tailscale?.installed ?? false
                Layout.fillWidth: true
                implicitHeight: tailscaleRow.implicitHeight + 24
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer2
                readonly property bool running: page.data.tailscale?.state === "Running"

                RowLayout {
                    id: tailscaleRow
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: 12
                    }
                    spacing: 12
                    MaterialSymbol {
                        text: "hub"
                        iconSize: Appearance.font.pixelSize.huge
                        color: tailscaleCard.running ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            text: "Tailscale"
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            Layout.fillWidth: true
                            color: Appearance.colors.colSubtext
                            text: tailscaleCard.running
                                ? [Translation.tr("Connected"), page.data.tailscale.ip, page.data.tailscale.tailnet].filter(x => x).join(" · ")
                                : Translation.tr("Disconnected")
                        }
                    }
                    RippleButtonWithIcon {
                        materialIcon: tailscaleCard.running ? "link_off" : "link"
                        mainText: tailscaleCard.running ? Translation.tr("Disconnect") : Translation.tr("Connect")
                        spinning: page.busy.startsWith("tailscale")
                        enabled: page.busy === ""
                        onClicked: page.act("tailscale", ["tailscale", tailscaleCard.running ? "down" : "up"])
                    }
                }
            }

            Repeater {
                model: page.vpnConnections
                delegate: ConnectionRow {}
            }

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.smaller
                text: Translation.tr("Proton VPN appears here while it is connected from its app.")
            }
        }

        // --- Interfaces virtuales (Docker, puentes) -----------------------------------------------------------
        ContentSection {
            icon: "device_hub"
            title: Translation.tr("Virtual interfaces")

            ConfigSwitch {
                buttonIcon: "visibility"
                text: Translation.tr("Show Docker, bridges and loopback (%1)").arg(page.virtualConnections.length)
                checked: page.showVirtual
                onCheckedChanged: page.showVirtual = checked
            }
            Repeater {
                model: page.showVirtual ? page.virtualConnections : []
                delegate: RowLayout {
                    id: virtualRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    spacing: 10
                    MaterialSymbol {
                        text: page.typeIcon(virtualRow.modelData.type, true)
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: virtualRow.modelData.name
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        text: page.typeName(virtualRow.modelData.type)
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }

    // --- Ajustes de una conexión: ventana emergente (desde "Settings" de la conexión activa) ---------------
    Popup {
        id: settingsPopup
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(600, parent.width - 80)
        height: Math.min(popupColumn.implicitHeight + 32, parent.height - 80)
        modal: true
        dim: true
        padding: 16
        onClosed: {
            page.selected = "";
            page.confirmForget = "";
        }
        Overlay.modal: Rectangle {
            color: ColorUtils.transparentize("#000000", 0.45)
        }
        background: Rectangle {
            radius: Appearance.rounding.large
            color: Appearance.m3colors.m3surfaceContainerHigh
        }

        contentItem: ColumnLayout {
            id: popupColumn
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: page.connectionOf(page.selected)?.name ?? ""
                    font.pixelSize: Appearance.font.pixelSize.title
                    color: Appearance.m3colors.m3onSurface
                }
                RippleButton {
                    implicitWidth: 36
                    implicitHeight: 36
                    buttonRadius: Appearance.rounding.full
                    onClicked: settingsPopup.close()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        text: "close"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.m3colors.m3onSurface
                    }
                }
            }
            StyledFlickable {
                id: popupFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: popupEditor.implicitHeight
                contentHeight: popupEditor.implicitHeight
                clip: true
                ConnectionEditor {
                    id: popupEditor
                    width: popupFlick.width
                    conn: page.connectionOf(page.selected) ?? null
                }
            }
        }
    }

    // --- Componentes -------------------------------------------------------------------------------------

    component DetailRow: RowLayout {
        property string label
        property string value
        visible: value !== ""
        Layout.fillWidth: true
        spacing: 10
        StyledText {
            Layout.minimumWidth: 70
            text: parent.label
            color: Appearance.colors.colSubtext
        }
        StyledText {
            Layout.fillWidth: true
            text: parent.value
            color: Appearance.colors.colOnLayer2
            wrapMode: Text.WrapAnywhere
        }
    }

    component PasswordField: RowLayout {
        id: passwordRow
        property alias text: field.text
        property string placeholder: Translation.tr("Password")
        spacing: 6
        MaterialTextField {
            id: field
            property bool revealed: false
            Layout.fillWidth: true
            placeholderText: passwordRow.placeholder
            echoMode: revealed ? TextInput.Normal : TextInput.Password
        }
        RippleButton {
            implicitWidth: 36
            implicitHeight: 36
            buttonRadius: Appearance.rounding.full
            onClicked: field.revealed = !field.revealed
            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                text: field.revealed ? "visibility_off" : "visibility"
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnSecondaryContainer
            }
        }
    }

    // Botón de acción a la vista en cada fila (Conectar / Desconectar), sin tener que desplegarla.
    component QuickActionButton: RippleButtonWithIcon {
        property bool active: false
        property string busyKey
        materialIcon: active ? "link_off" : "link"
        mainText: active ? Translation.tr("Disconnect") : Translation.tr("Connect")
        spinning: page.busy === busyKey
        enabled: page.busy === ""
        colBackground: active ? Appearance.colors.colLayer2 : Appearance.colors.colPrimaryContainer
    }

    // Red Wi-Fi al alcance. Guardada: conecta directo y se puede desplegar su configuración.
    // Nueva y con contraseña: al tocar Conectar se despliega el campo de contraseña.
    component NetworkRow: ColumnLayout {
        id: netRow
        required property var modelData
        readonly property var net: modelData
        readonly property var saved: net.saved ? page.connectionOf(net.saved) : null
        readonly property bool askingPassword: page.joining === net.ssid
        Layout.fillWidth: true
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: netHeader.implicitHeight + 16
            radius: Appearance.rounding.normal
            color: netMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
            HoverHandler {
                id: netMouse
                readonly property bool containsMouse: hovered
            }
            RowLayout {
                id: netHeader
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 8
                    rightMargin: 8
                }
                spacing: 12
                MaterialSymbol {
                    text: netRow.net.icon
                    fill: 1
                    iconSize: Appearance.font.pixelSize.huge
                    color: netRow.net.active ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: netRow.net.ssid
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: netRow.net.active ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        text: [netRow.net.active ? Translation.tr("Connected") : netRow.saved ? Translation.tr("Saved") : "",
                               netRow.net.band, Translation.tr("Signal %1").arg(page.qualityLabel(netRow.net.quality).toLowerCase()),
                               netRow.net.secure ? netRow.net.security : Translation.tr("Open")].filter(x => x).join(" · ")
                    }
                }
                MaterialSymbol {
                    visible: netRow.net.secure
                    text: "lock"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colSubtext
                }
                QuickActionButton {
                    active: netRow.net.active
                    busyKey: netRow.saved ? `toggle:${netRow.saved.uuid}` : `join:${netRow.net.ssid}`
                    onClicked: {
                        if (netRow.saved) {
                            page.act(busyKey, [netRow.net.active ? "down" : "up", netRow.saved.uuid]);
                        } else if (netRow.net.secure) {
                            page.joining = netRow.askingPassword ? "" : netRow.net.ssid;
                        } else {
                            page.act(busyKey, ["connect-wifi", netRow.net.ssid]);
                        }
                    }
                }
            }
        }

        // Contraseña de una red nueva
        RowLayout {
            visible: netRow.askingPassword
            Layout.fillWidth: true
            Layout.leftMargin: 44
            Layout.rightMargin: 8
            Layout.bottomMargin: 6
            spacing: 8
            PasswordField {
                id: joinPassword
                Layout.fillWidth: true
                placeholder: Translation.tr("Password for %1").arg(netRow.net.ssid)
            }
            RippleButtonWithIcon {
                materialIcon: "link"
                mainText: Translation.tr("Connect")
                colBackground: Appearance.colors.colPrimaryContainer
                spinning: page.busy === `join:${netRow.net.ssid}`
                enabled: page.busy === "" && joinPassword.text.length >= 8
                onClicked: page.act(`join:${netRow.net.ssid}`, ["connect-wifi", netRow.net.ssid], { NM_PASSWORD: joinPassword.text })
            }
        }
    }

    // Fila de una conexión guardada (Ethernet, VPN, Wi-Fi fuera de alcance) con su acción a la vista.
    component ConnectionRow: ColumnLayout {
        id: row
        required property var modelData
        readonly property var conn: modelData
        readonly property bool forgetOnly: conn.type === "wifi" && !conn.active
        Layout.fillWidth: true
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: header.implicitHeight + 16
            radius: Appearance.rounding.normal
            color: rowMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
            HoverHandler {
                id: rowMouse
                readonly property bool containsMouse: hovered
            }
            RowLayout {
                id: header
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 8
                    rightMargin: 8
                }
                spacing: 12
                MaterialSymbol {
                    text: page.typeIcon(row.conn.type, row.conn.active)
                    fill: row.conn.active ? 1 : 0
                    iconSize: Appearance.font.pixelSize.huge
                    color: row.conn.active ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: row.conn.name
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        color: row.conn.active ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        text: [page.typeName(row.conn.type), row.conn.active ? Translation.tr("Connected") : page.lastUsed(row.conn.lastUsed),
                               row.conn.autoconnect ? "" : Translation.tr("manual")].filter(x => x).join(" · ")
                    }
                }
                // Una red Wi-Fi guardada que no está al alcance no se puede conectar: solo olvidarla.
                QuickActionButton {
                    visible: !row.forgetOnly
                    active: row.conn.active
                    busyKey: `toggle:${row.conn.uuid}`
                    onClicked: page.act(busyKey, [row.conn.active ? "down" : "up", row.conn.uuid])
                }
                RippleButtonWithIcon {
                    visible: row.forgetOnly
                    readonly property bool confirming: page.confirmForget === row.conn.uuid
                    materialIcon: confirming ? "warning" : "delete"
                    mainText: confirming ? Translation.tr("Forget it?") : Translation.tr("Forget")
                    spinning: page.busy === `delete:${row.conn.uuid}`
                    enabled: page.busy === ""
                    onClicked: {
                        if (!confirming) {
                            page.confirmForget = row.conn.uuid;
                            return;
                        }
                        page.act(`delete:${row.conn.uuid}`, ["delete", row.conn.uuid]);
                    }
                }
            }
        }
    }

    // Configuración de una conexión guardada (lo que mostraba la ventana de KDE).
    component ConnectionEditor: Rectangle {
        id: editor
        property var conn
        readonly property var s: visible ? page.settings : ({})
        readonly property bool ready: visible && s["connection.id"] !== undefined
        readonly property bool wifi: conn?.type === "wifi"
        readonly property bool vpn: ["vpn", "wireguard"].includes(conn?.type)
        readonly property string prefix: wifi ? "802-11-wireless" : "802-3-ethernet"
        property string method: "auto"
        property string ipv6: "auto"
        property string metered: "unknown"
        property string mac: "permanent"

        implicitHeight: editorColumn.implicitHeight + 24
        color: "transparent"

        // Al llegar los ajustes se copian a los campos (que editan copias hasta Guardar).
        onReadyChanged: {
            if (!ready) return;
            editor.method = s["ipv4.method"] === "manual" ? "manual" : "auto";
            editor.ipv6 = s["ipv6.method"] === "disabled" || s["ipv6.method"] === "ignore" ? "disabled" : "auto";
            editor.metered = s["connection.metered"] || "unknown";
            const cloned = s[`${editor.prefix}.cloned-mac-address`] || "";
            editor.mac = ["random", "stable"].includes(cloned) ? cloned : "permanent";
            addressField.text = s["ipv4.addresses"];
            gatewayField.text = s["ipv4.gateway"];
            dnsField.text = s["ipv4.dns"];
            const mtu = s[`${editor.prefix}.mtu`];
            mtuField.text = mtu && mtu !== "auto" && mtu !== "0" ? mtu : "";
            passwordField.text = "";
        }

        MaterialLoadingIndicator {
            visible: editor.visible && !editor.ready
            anchors.centerIn: parent
            implicitSize: 32
        }

        ColumnLayout {
            id: editorColumn
            visible: editor.ready
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 12
            }
            spacing: 8

            ConfigSwitch {
                buttonIcon: "autorenew"
                text: Translation.tr("Connect automatically")
                checked: editor.s["connection.autoconnect"] === "yes"
                onCheckedChanged: {
                    if (!editor.ready || checked === (editor.s["connection.autoconnect"] === "yes")) return;
                    page.act(`auto:${editor.conn.uuid}`, ["modify", editor.conn.uuid, "connection.autoconnect", checked ? "yes" : "no"]);
                }
            }

            ContentSubsection {
                visible: editor.wifi
                title: Translation.tr("Password")
                tooltip: Translation.tr("NetworkManager does not let apps read the saved password; type a new one to change it.")
                PasswordField {
                    id: passwordField
                    Layout.fillWidth: true
                    placeholder: Translation.tr("New password")
                }
            }

            ContentSubsection {
                visible: !editor.vpn
                title: Translation.tr("IP address")
                ConfigSelectionArray {
                    currentValue: editor.method
                    onSelected: newValue => editor.method = newValue
                    options: [
                        { displayName: Translation.tr("Automatic (DHCP)"), icon: "auto_mode", value: "auto" },
                        { displayName: Translation.tr("Manual"), icon: "edit", value: "manual" }
                    ]
                }
                MaterialTextField {
                    id: addressField
                    visible: editor.method === "manual"
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Address with prefix, e.g. 192.168.1.50/24")
                }
                MaterialTextField {
                    id: gatewayField
                    visible: editor.method === "manual"
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Gateway, e.g. 192.168.1.1")
                }
                MaterialTextField {
                    id: dnsField
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("DNS servers, comma separated (empty = the router's)")
                }
            }

            ContentSubsection {
                visible: !editor.vpn
                title: Translation.tr("Advanced")
                StyledText {
                    text: "IPv6"
                    color: Appearance.colors.colSubtext
                }
                ConfigSelectionArray {
                    currentValue: editor.ipv6
                    onSelected: newValue => editor.ipv6 = newValue
                    options: [
                        { displayName: Translation.tr("Automatic"), icon: "auto_mode", value: "auto" },
                        { displayName: Translation.tr("Off"), icon: "block", value: "disabled" }
                    ]
                }
                StyledText {
                    text: editor.wifi ? Translation.tr("Private address (MAC)") : Translation.tr("MAC address")
                    color: Appearance.colors.colSubtext
                }
                ConfigSelectionArray {
                    currentValue: editor.mac
                    onSelected: newValue => editor.mac = newValue
                    options: [
                        { displayName: Translation.tr("Device's own"), icon: "memory", value: "permanent" },
                        { displayName: Translation.tr("Random each time"), icon: "shuffle", value: "random" },
                        { displayName: Translation.tr("Private, fixed per network"), icon: "shield", value: "stable" }
                    ]
                }
                StyledText {
                    text: Translation.tr("Metered connection (limits background downloads)")
                    color: Appearance.colors.colSubtext
                }
                ConfigSelectionArray {
                    currentValue: editor.metered
                    onSelected: newValue => editor.metered = newValue
                    options: [
                        { displayName: Translation.tr("Automatic"), icon: "auto_mode", value: "unknown" },
                        { displayName: Translation.tr("Yes"), icon: "data_usage", value: "yes" },
                        { displayName: Translation.tr("No"), icon: "all_inclusive", value: "no" }
                    ]
                }
                MaterialTextField {
                    id: mtuField
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("MTU (empty = automatic)")
                    validator: IntValidator { bottom: 576; top: 9000 }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                RippleButtonWithIcon {
                    readonly property bool confirming: page.confirmForget === editor.conn?.uuid
                    materialIcon: confirming ? "warning" : "delete"
                    mainText: confirming ? Translation.tr("Forget it?") : Translation.tr("Forget")
                    enabled: page.busy === ""
                    onClicked: {
                        if (!confirming) {
                            page.confirmForget = editor.conn.uuid;
                            return;
                        }
                        page.act(`delete:${editor.conn.uuid}`, ["delete", editor.conn.uuid]);
                    }
                }
                Item { Layout.fillWidth: true }
                RippleButtonWithIcon {
                    visible: !editor.vpn
                    materialIcon: "save"
                    mainText: Translation.tr("Save")
                    spinning: page.busy === `save:${editor.conn?.uuid}`
                    enabled: page.busy === "" && (editor.method === "auto" || addressField.text.trim() !== "")
                    colBackground: Appearance.colors.colPrimaryContainer
                    onClicked: {
                        const uuid = editor.conn.uuid;
                        const dns = dnsField.text.split(/[\s,]+/).filter(x => x).join(",");
                        const args = ["modify", uuid, "ipv4.method", editor.method,
                                      "ipv4.dns", dns, "ipv4.ignore-auto-dns", dns ? "yes" : "no",
                                      "ipv6.method", editor.ipv6, "connection.metered", editor.metered,
                                      `${editor.prefix}.cloned-mac-address`, editor.mac,
                                      `${editor.prefix}.mtu`, mtuField.text.trim() || "0"];
                        if (editor.method === "manual") args.push("ipv4.addresses", addressField.text.trim(), "ipv4.gateway", gatewayField.text.trim());
                        else args.push("ipv4.addresses", "", "ipv4.gateway", "");
                        if (editor.wifi && passwordField.text !== "") args.push("802-11-wireless-security.psk", passwordField.text);
                        page.act(`save:${uuid}`, args);
                    }
                }
            }
        }
    }
}
