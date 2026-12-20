pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import qs.common
import qs.common.widgets
import qs.modules.settings.widgets

// Red, como la del shell viejo: conexión actual con sus detalles; Wi-Fi (redes al alcance, conectar, red
// oculta, guardadas fuera de alcance); Ethernet; VPN y Tailscale; interfaces virtuales. "Settings" de una
// conexión abre su edición (conectar solo, contraseña, IP/DNS, IPv6, MAC, medida, MTU). Todo va por
// scripts/network/nm.py (nmcli), el mismo del shell viejo.
Page {
    id: page
    title: "Network"
    description: "Current connection, Wi-Fi, Ethernet and VPN. Bluetooth has its own page."

    readonly property string script: Quickshell.shellPath("scripts/network/nm.py")
    property var data: ({ connections: [], active: [], tailscale: {}, wifiEnabled: true })
    property var networks: []
    property bool loaded: false
    property bool scanned: false
    property bool showVirtual: false
    property bool showAllNetworks: false
    readonly property int networksShown: 6
    property string selected: ""      // conexión en la ventana de ajustes (uuid)
    property var settings: ({})
    property string joining: ""       // red nueva a la que se le está pidiendo la contraseña (ssid)
    property bool addingHidden: false
    property string confirmForget: ""
    property string busy: ""          // acción en curso, p. ej. "up:<uuid>"
    property string error: ""
    property bool manualRefresh: false     // Refresh de Wi-Fi
    property bool vpnRefresh: false        // Refresh de VPN (cada uno con su propio estado)

    readonly property var wiredConnections: data.connections.filter(c => !c.virtual && c.type === "ethernet")
    // Guardadas que no están al alcance (las que sí, salen en la lista de redes)
    readonly property var savedWifiOutOfRange: data.connections.filter(c => c.type === "wifi" && !page.networks.some(n => n.saved === c.uuid))
    readonly property var vpnConnections: data.connections.filter(c => ["vpn", "wireguard"].includes(c.type))
    readonly property var virtualConnections: data.connections.filter(c => c.virtual)
    readonly property bool scanning: scanProc.running
    onScanningChanged: if (!scanning) manualRefresh = false

    function refresh(rescan) {
        if (!listProc.running) listProc.running = true;
        if (!scanProc.running && Networking.wifiEnabled) {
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
    function openSettings(uuid) {
        page.confirmForget = "";
        page.selected = uuid;
        page.settings = {};
        showProc.command = ["python3", page.script, "show", uuid];
        showProc.running = true;
        editor.open = true;
    }
    function forget(uuid) {
        if (page.confirmForget !== uuid) { page.confirmForget = uuid; return; }
        page.act(`delete:${uuid}`, ["delete", uuid]);
    }
    function connectionOf(uuid) { return page.data.connections.find(c => c.uuid === uuid); }
    function typeIcon(type, active) {
        if (type === "wifi") return active ? "wifi" : "wifi_off";
        if (type === "ethernet") return "lan";
        if (type === "vpn" || type === "wireguard") return "vpn_key";
        if (type === "bridge") return "device_hub";
        return "settings_ethernet";
    }
    function typeName(type) {
        return ({ wifi: "Wi-Fi", ethernet: "Ethernet", vpn: "VPN", wireguard: "WireGuard", bridge: "Bridge", loopback: "Loopback" })[type] ?? type;
    }
    function qualityLabel(q) { return ({ excellent: "Excellent", good: "Good", fair: "Fair", weak: "Weak" })[q] ?? ""; }
    function lastUsed(seconds) {
        if (!seconds) return "never used";
        const days = Math.floor((Date.now() / 1000 - seconds) / 86400);
        return days < 1 ? "used today" : days === 1 ? "used yesterday" : `used ${days} days ago`;
    }

    Component.onCompleted: refresh(true)
    // Refleja lo que cambia desde fuera (sidebar, un cable, la app de una VPN) mientras está abierta
    Timer { running: true; repeat: true; interval: 5000; onTriggered: page.refresh(false) }
    Timer { id: refreshSoon; interval: 2500; onTriggered: page.refresh(true) }
    Connections { target: Networking; function onWifiEnabledChanged() { refreshSoon.restart(); } }

    Process {
        id: listProc
        command: ["python3", page.script, "list"]
        onRunningChanged: if (!running) page.vpnRefresh = false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (r.ok) { page.data = r; page.loaded = true; } else page.error = r.error;
                } catch (e) {}
            }
        }
    }
    Process {
        id: scanProc
        stdout: StdioCollector {
            onStreamFinished: { try { const r = JSON.parse(text); if (r.ok) { page.networks = r.networks; page.scanned = true; } } catch (e) {} }
        }
    }
    Process {
        id: showProc
        stdout: StdioCollector {
            onStreamFinished: { try { const r = JSON.parse(text); if (r.ok && r.uuid === page.selected) page.settings = r.settings; } catch (e) {} }
        }
    }
    Process {
        id: actionProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (!r.ok) page.error = r.error;
                    else if (page.busy.startsWith("join:") || page.busy === "hidden") { page.joining = ""; page.addingHidden = false; }
                    else if (page.busy.startsWith("save:") || page.busy.startsWith("delete:")) editor.close();
                } catch (e) {}
            }
        }
        onExited: {
            if (page.busy.startsWith("delete:")) page.confirmForget = "";
            page.busy = "";
            page.refresh(false);
            if (editor.open && page.selected) { showProc.command = ["python3", page.script, "show", page.selected]; showProc.running = true; }
        }
    }

    // ---------- piezas ----------
    component Detail: Row {
        property string label
        property string value
        visible: value !== ""
        width: parent?.width ?? 0
        spacing: Theme.s(10)
        Label { width: Theme.s(76); text: parent.label; color: Theme.textDim; font.pixelSize: Theme.s(12) }
        Label { width: parent.width - Theme.s(86); text: parent.value; color: Theme.text; font.pixelSize: Theme.s(12); wrapMode: Text.WrapAnywhere; elide: Text.ElideNone }
    }
    component SubHeading: Label {
        topPadding: Theme.s(12); bottomPadding: Theme.s(4)
        font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8); color: Theme.textDim
    }
    component Empty: Label { topPadding: Theme.s(12); bottomPadding: Theme.s(12); color: Theme.textDim }
    // Fila con ícono, dos líneas de texto y acciones a la derecha
    component ListRow: Rectangle {
        id: lr
        property string icon
        property bool iconFill: false
        property bool highlight: false
        property string title
        property string sub
        default property alias actions: acts.data
        width: parent?.width ?? 0
        height: Theme.s(52)
        radius: Theme.radiusControl
        color: hov.hovered ? Theme.layer2 : "transparent"
        Behavior on color { ColorAnim { duration: 120 } }
        HoverHandler { id: hov }
        Rectangle {
            id: badge
            x: Theme.s(6); anchors.verticalCenter: parent.verticalCenter
            width: Theme.s(34); height: width; radius: width / 2
            color: lr.highlight ? Theme.primaryContainer : Theme.layer2
            Icon { anchors.centerIn: parent; text: lr.icon; fill: lr.iconFill; size: Theme.s(18); color: lr.highlight ? Theme.textOnPrimaryContainer : Theme.textDim }
        }
        Column {
            anchors { left: badge.right; leftMargin: Theme.s(12); right: acts.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            Label { width: parent.width; text: lr.title; color: Theme.textHi; font.weight: Font.Medium }
            Label { width: parent.width; visible: text !== ""; text: lr.sub; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
        }
        Row { id: acts; anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter } spacing: Theme.s(6) }
    }

    Notice { visible: page.error !== ""; icon: "error"; tone: Theme.error; text: page.error; action: "Dismiss"; onActed: page.error = "" }

    // ---------- conectado ----------
    Section {
        icon: "network_check"; title: "Connected"
        Empty { visible: !page.loaded; text: "Loading…" }
        Empty { visible: page.loaded && page.data.active.length === 0; text: "Not connected" }
        Repeater {
            model: page.data.active
            delegate: Column {
                id: card
                required property var modelData
                required property int index
                readonly property var info: modelData
                readonly property bool wifi: info.type === "wifi"
                width: parent.width
                topPadding: Theme.s(10); bottomPadding: Theme.s(12)
                spacing: Theme.s(10)
                Rectangle { visible: card.index > 0; width: parent.width; height: 1; color: Theme.line }
                Item {
                    width: parent.width; height: Theme.s(46)
                    Rectangle {
                        id: big
                        width: Theme.s(44); height: width; radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.primaryContainer
                        Icon { anchors.centerIn: parent; text: card.wifi ? "wifi" : "lan"; fill: true; size: Theme.s(22); color: Theme.textOnPrimaryContainer }
                    }
                    Column {
                        anchors { left: big.right; leftMargin: Theme.s(12); right: cardActs.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        Label { width: parent.width; text: card.wifi ? (card.info.ssid || card.info.connection) : card.info.connection; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.Medium }
                        Label {
                            width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(12)
                            text: card.wifi
                                ? [card.info.standard || "Wi-Fi", card.info.band, `Signal ${page.qualityLabel(card.info.quality).toLowerCase()}`, card.info.security].filter(x => x).join(" · ")
                                : ["Ethernet", card.info.speed, card.info.device].filter(x => x).join(" · ")
                        }
                    }
                    Row {
                        id: cardActs
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(6)
                        ActionButton { visible: card.info.uuid !== ""; icon: "tune"; text: "Settings"; onClicked: page.openSettings(card.info.uuid) }
                        ActionButton { icon: "link_off"; text: "Disconnect"; spinning: page.busy === `down:${card.info.uuid}`
                            enabled: page.busy === "" && card.info.uuid !== ""; onClicked: page.act(`down:${card.info.uuid}`, ["down", card.info.uuid]) }
                    }
                }
                Grid {
                    width: parent.width
                    columns: 2
                    columnSpacing: Theme.s(24); rowSpacing: Theme.s(6)
                    readonly property real colW: (width - columnSpacing) / 2
                    Detail { width: parent.colW; label: "IPv4"; value: card.info.ipv4.join(", ") }
                    Detail { width: parent.colW; label: "Gateway"; value: card.info.gateway }
                    Detail { width: parent.colW; label: "DNS"; value: card.info.dns.join(", ") }
                    Detail { width: parent.colW; label: "IPv6"; value: card.info.ipv6.join(", ") }
                    Detail { width: parent.colW; label: "MAC"; value: card.info.mac }
                    Detail { width: parent.colW; label: "MTU"; value: card.info.mtu }
                    Detail { width: parent.colW; label: "Signal"
                        value: card.wifi ? [page.qualityLabel(card.info.quality), card.info.dbm !== undefined ? `${card.info.dbm} dBm` : "", `${card.info.signal ?? 0}%`].filter(x => x).join(" · ") : "" }
                    Detail { width: parent.colW; label: "Band"
                        value: card.wifi ? [card.info.band, card.info.channel ? `channel ${card.info.channel}` : "", card.info.width ?? ""].filter(x => x).join(" · ") : "" }
                    Detail { width: parent.colW; label: "Speed"
                        value: card.wifi ? (card.info.linkSpeed || (card.info.idle ? "Idle, rises while transferring" : "")) : (card.info.speed ?? "") }
                }
            }
        }
    }

    // ---------- Wi-Fi ----------
    Section {
        icon: "wifi"; title: "Wi-Fi"
        actions: [
            ActionButton { visible: Networking.wifiEnabled; icon: "refresh"; text: page.manualRefresh ? "Searching…" : "Refresh"; spinning: page.manualRefresh
                onClicked: { page.manualRefresh = true; page.refresh(true); } },
            Switch { anchors.verticalCenter: parent?.verticalCenter; checked: Networking.wifiEnabled; onToggled: Networking.wifiEnabled = !Networking.wifiEnabled }
        ]
        Empty { visible: !Networking.wifiEnabled; text: "Wi-Fi is off" }
        SubHeading { visible: Networking.wifiEnabled; text: "AVAILABLE NETWORKS" }
        Empty { visible: Networking.wifiEnabled && page.networks.length === 0; text: page.scanning || !page.scanned ? "Searching…" : "No networks found" }
        Repeater {
            model: !Networking.wifiEnabled ? [] : page.showAllNetworks ? page.networks : page.networks.slice(0, page.networksShown)
            delegate: Column {
                id: net
                required property var modelData
                readonly property var n: modelData
                readonly property var saved: n.saved ? page.connectionOf(n.saved) : null
                readonly property bool asking: page.joining === n.ssid
                width: parent.width
                spacing: Theme.s(4)
                ListRow {
                    icon: net.n.icon; iconFill: true; highlight: net.n.active
                    title: net.n.ssid
                    sub: [net.n.active ? "Connected" : net.saved ? "Saved" : "", net.n.band, `Signal ${page.qualityLabel(net.n.quality).toLowerCase()}`, net.n.secure ? net.n.security : "Open"].filter(x => x).join(" · ")
                    Icon { visible: net.n.secure; text: "lock"; size: Theme.s(15); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    ActionButton { visible: !!net.saved; icon: "tune"; onClicked: page.openSettings(net.saved.uuid) }
                    ActionButton {
                        readonly property string key: net.saved ? `toggle:${net.saved.uuid}` : `join:${net.n.ssid}`
                        icon: net.n.active ? "link_off" : "link"; text: net.n.active ? "Disconnect" : "Connect"
                        primary: !net.n.active; spinning: page.busy === key; enabled: page.busy === ""
                        onClicked: {
                            if (net.saved) page.act(key, [net.n.active ? "down" : "up", net.saved.uuid]);
                            else if (net.n.secure) { page.joining = net.asking ? "" : net.n.ssid; if (!net.asking) joinPass.input.forceActiveFocus(); }
                            else page.act(key, ["connect-wifi", net.n.ssid]);
                        }
                    }
                }
                // Contraseña de una red nueva
                Row {
                    visible: net.asking
                    x: Theme.s(52)
                    spacing: Theme.s(6)
                    bottomPadding: Theme.s(6)
                    TextBox { id: joinPass; width: Theme.s(280); placeholder: `Password for ${net.n.ssid}`; input.echoMode: TextInput.Password
                        onAccepted: if (text.length >= 8) joinBtn.clicked(null)
                        input.Keys.onEscapePressed: page.joining = "" }
                    ActionButton { id: joinBtn; icon: "link"; text: "Connect"; primary: true; spinning: page.busy === `join:${net.n.ssid}`
                        enabled: page.busy === "" && joinPass.text.length >= 8
                        onClicked: { page.act(`join:${net.n.ssid}`, ["connect-wifi", net.n.ssid], { NM_PASSWORD: joinPass.text }); joinPass.text = ""; } }
                }
            }
        }
        Row {
            visible: Networking.wifiEnabled
            spacing: Theme.s(6)
            topPadding: Theme.s(6); bottomPadding: Theme.s(8)
            ActionButton { visible: page.networks.length > page.networksShown; icon: page.showAllNetworks ? "expand_less" : "expand_more"
                text: page.showAllNetworks ? "Show fewer" : `Show all (${page.networks.length})`; onClicked: page.showAllNetworks = !page.showAllNetworks }
            ActionButton { visible: !page.addingHidden; icon: "add"; text: "Connect to a hidden network"; onClicked: page.addingHidden = true }
        }
        // Red oculta: no aparece al buscar, se escribe el nombre
        Column {
            visible: page.addingHidden && Networking.wifiEnabled
            width: parent.width
            spacing: Theme.s(6)
            bottomPadding: Theme.s(10)
            Label { text: "Hidden network"; color: Theme.textHi; font.weight: Font.Medium }
            Row {
                spacing: Theme.s(6)
                TextBox { id: hiddenSsid; width: Theme.s(220); placeholder: "Network name (SSID)" }
                TextBox { id: hiddenPass; width: Theme.s(240); placeholder: "Password (empty if open)"; input.echoMode: TextInput.Password }
                ActionButton { icon: "close"; text: "Cancel"; onClicked: page.addingHidden = false }
                ActionButton { icon: "link"; text: "Connect"; primary: true; spinning: page.busy === "hidden"
                    enabled: page.busy === "" && hiddenSsid.text.trim() !== ""
                    onClicked: page.act("hidden", ["connect-wifi", hiddenSsid.text.trim(), "--hidden"], { NM_PASSWORD: hiddenPass.text }) }
            }
        }
        SubHeading { visible: page.savedWifiOutOfRange.length > 0; text: "SAVED, NOT IN RANGE" }
        Repeater {
            model: page.savedWifiOutOfRange
            delegate: ListRow {
                id: savedRow
                required property var modelData
                icon: "wifi_off"
                title: modelData.name
                sub: [page.lastUsed(modelData.lastUsed), modelData.autoconnect ? "" : "manual"].filter(x => x).join(" · ")
                ActionButton { icon: "tune"; onClicked: page.openSettings(savedRow.modelData.uuid) }
                ActionButton {
                    readonly property bool confirming: page.confirmForget === savedRow.modelData.uuid
                    icon: confirming ? "warning" : "delete"; text: confirming ? "Forget it?" : "Forget"
                    spinning: page.busy === `delete:${savedRow.modelData.uuid}`; enabled: page.busy === ""
                    onClicked: page.forget(savedRow.modelData.uuid)
                }
            }
        }
        Item { width: 1; height: Theme.s(6) }
    }

    // ---------- Ethernet y VPN: conexiones guardadas con su acción a la vista ----------
    component ConnectionRow: ListRow {
        id: cr
        required property var modelData
        required property Item pg          // la página (los componentes en línea no ven sus ids)
        readonly property var c: modelData
        icon: cr.pg.typeIcon(c.type, c.active); iconFill: c.active; highlight: c.active
        title: c.name
        sub: [cr.pg.typeName(c.type), c.active ? "Connected" : cr.pg.lastUsed(c.lastUsed), c.autoconnect ? "" : "manual"].filter(x => x).join(" · ")
        ActionButton { icon: "tune"; onClicked: cr.pg.openSettings(cr.c.uuid) }
        ActionButton { icon: cr.c.active ? "link_off" : "link"; text: cr.c.active ? "Disconnect" : "Connect"; primary: !cr.c.active
            spinning: cr.pg.busy === `toggle:${cr.c.uuid}`; enabled: cr.pg.busy === ""
            onClicked: cr.pg.act(`toggle:${cr.c.uuid}`, [cr.c.active ? "down" : "up", cr.c.uuid]) }
    }
    Section {
        icon: "lan"; title: "Ethernet"
        Empty { visible: page.loaded && page.wiredConnections.length === 0; text: "No wired connections" }
        Repeater { model: page.wiredConnections; delegate: ConnectionRow { pg: page } }
        Item { width: 1; height: Theme.s(4) }
    }
    Section {
        icon: "vpn_lock"; title: "VPN"
        actions: ActionButton { icon: "refresh"; text: listProc.running && page.vpnRefresh ? "Refreshing…" : "Refresh"; spinning: listProc.running && page.vpnRefresh
            onClicked: { page.vpnRefresh = true; if (!listProc.running) listProc.running = true; } }
        // Tailscale no es una conexión de NetworkManager: va con su CLI
        ListRow {
            id: tailscale
            readonly property bool running: page.data.tailscale?.state === "Running"
            visible: page.data.tailscale?.installed ?? false
            icon: "hub"; highlight: running
            title: "Tailscale"
            sub: running ? ["Connected", page.data.tailscale.ip, page.data.tailscale.tailnet].filter(x => x).join(" · ") : "Disconnected"
            ActionButton { icon: tailscale.running ? "link_off" : "link"; text: tailscale.running ? "Disconnect" : "Connect"; primary: !tailscale.running
                spinning: page.busy === "tailscale"; enabled: page.busy === ""
                onClicked: page.act("tailscale", ["tailscale", tailscale.running ? "down" : "up"]) }
        }
        Repeater { model: page.vpnConnections; delegate: ConnectionRow { pg: page } }
        Empty { visible: page.loaded && page.vpnConnections.length === 0 && !(page.data.tailscale?.installed ?? false); text: "No VPNs set up" }
        Label { width: parent.width; topPadding: Theme.s(6); bottomPadding: Theme.s(10); text: "Proton VPN appears here while it's connected from its app."
            color: Theme.textDim; font.pixelSize: Theme.s(11.5); wrapMode: Text.WordWrap; elide: Text.ElideNone }
    }

    Section {
        icon: "device_hub"; title: "Virtual interfaces"
        SettingRow { divider: false; label: "Show Docker, bridges and loopback"; description: `${page.virtualConnections.length} interfaces`
            Switch { checked: page.showVirtual; onToggled: page.showVirtual = !page.showVirtual } }
        Repeater {
            model: page.showVirtual ? page.virtualConnections : []
            delegate: ListRow {
                required property var modelData
                icon: page.typeIcon(modelData.type, true)
                title: modelData.name
                sub: [page.typeName(modelData.type), modelData.device].filter(x => x).join(" · ")
            }
        }
    }

    Section {
        icon: "settings_ethernet"; title: "Advanced"
        SettingRow {
            divider: false
            label: "Connection editor"
            description: "Everything else NetworkManager can do: VPN imports, 802.1X, bonds"
            ActionButton { icon: "open_in_new"; text: "Open"; onClicked: Quickshell.execDetached(["nm-connection-editor"]) }
        }
    }

    // ---------- ajustes de una conexión ----------
    Modal {
        id: editor
        readonly property var conn: page.connectionOf(page.selected) ?? null
        readonly property var s: page.settings
        readonly property bool ready: open && s["connection.id"] !== undefined
        readonly property bool wifi: conn?.type === "wifi"
        readonly property bool vpn: ["vpn", "wireguard"].includes(conn?.type)
        readonly property string prefix: wifi ? "802-11-wireless" : "802-3-ethernet"
        property string method: "auto"
        property string ipv6: "auto"
        property string metered: "unknown"
        property string mac: "permanent"
        icon: page.typeIcon(conn?.type ?? "", true)
        title: conn?.name ?? ""
        subtitle: page.typeName(conn?.type ?? "")
        onClosed: { page.selected = ""; page.confirmForget = ""; }
        // Al llegar los ajustes se copian a los campos (que editan copias hasta Save)
        onReadyChanged: {
            if (!ready) return;
            method = s["ipv4.method"] === "manual" ? "manual" : "auto";
            ipv6 = s["ipv6.method"] === "disabled" || s["ipv6.method"] === "ignore" ? "disabled" : "auto";
            metered = s["connection.metered"] || "unknown";
            const cloned = s[`${prefix}.cloned-mac-address`] || "";
            mac = ["random", "stable"].includes(cloned) ? cloned : "permanent";
            addressField.text = s["ipv4.addresses"]; gatewayField.text = s["ipv4.gateway"]; dnsField.text = s["ipv4.dns"];
            const mtu = s[`${prefix}.mtu`];
            mtuField.text = mtu && mtu !== "auto" && mtu !== "0" ? mtu : "";
            passwordField.text = "";
        }

        Label { visible: !editor.ready; text: "Loading…"; color: Theme.textDim }
        Column {
            visible: editor.ready
            width: parent.width
            spacing: 0
            SettingRow { divider: false; icon: "autorenew"; label: "Connect automatically"
                Switch { checked: editor.s["connection.autoconnect"] === "yes"
                    onToggled: page.act(`auto:${editor.conn.uuid}`, ["modify", editor.conn.uuid, "connection.autoconnect", checked ? "no" : "yes"]) } }
            SettingRow { visible: editor.wifi; icon: "key"; label: "Password"; description: "Saved passwords can't be read back; type a new one to change it"
                TextBox { id: passwordField; width: Theme.s(220); placeholder: "New password"; input.echoMode: TextInput.Password } }
            SettingRow { visible: !editor.vpn; icon: "lan"; label: "IP address"
                Segmented { options: [{ value: "auto", label: "Automatic (DHCP)" }, { value: "manual", label: "Manual" }]; value: editor.method; onPicked: v => editor.method = v } }
            SettingRow { visible: !editor.vpn && editor.method === "manual"; label: "Address"; description: "With prefix, e.g. 192.168.1.50/24"
                TextBox { id: addressField; width: Theme.s(220); placeholder: "192.168.1.50/24" } }
            SettingRow { visible: !editor.vpn && editor.method === "manual"; label: "Gateway"
                TextBox { id: gatewayField; width: Theme.s(220); placeholder: "192.168.1.1" } }
            SettingRow { visible: !editor.vpn; icon: "dns"; label: "DNS servers"; description: "Comma separated; empty = the router's"
                TextBox { id: dnsField; width: Theme.s(220); placeholder: "1.1.1.1, 8.8.8.8" } }
            SettingRow { visible: !editor.vpn; icon: "language"; label: "IPv6"
                Segmented { options: [{ value: "auto", label: "Automatic" }, { value: "disabled", label: "Off" }]; value: editor.ipv6; onPicked: v => editor.ipv6 = v } }
            SettingRow { visible: !editor.vpn; icon: "fingerprint"; label: editor.wifi ? "Private address (MAC)" : "MAC address"
                Segmented { options: [{ value: "permanent", label: "Device's own" }, { value: "random", label: "Random" }, { value: "stable", label: "Fixed per network" }]
                    value: editor.mac; onPicked: v => editor.mac = v } }
            SettingRow { visible: !editor.vpn; icon: "data_usage"; label: "Metered"; description: "Limits background downloads"
                Segmented { options: [{ value: "unknown", label: "Automatic" }, { value: "yes", label: "Yes" }, { value: "no", label: "No" }]
                    value: editor.metered; onPicked: v => editor.metered = v } }
            SettingRow { visible: !editor.vpn; icon: "straighten"; label: "MTU"; description: "Empty = automatic"
                TextBox { id: mtuField; width: Theme.s(120); placeholder: "auto"; input.validator: IntValidator { bottom: 576; top: 9000 } } }
            Item {
                width: parent.width; height: Theme.s(48)
                ActionButton {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool confirming: page.confirmForget === editor.conn?.uuid
                    icon: confirming ? "warning" : "delete"; text: confirming ? "Forget it?" : "Forget"
                    spinning: page.busy === `delete:${editor.conn?.uuid}`; enabled: page.busy === ""
                    onClicked: page.forget(editor.conn.uuid)
                }
                ActionButton {
                    visible: !editor.vpn
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    icon: "save"; text: "Save"; primary: true
                    spinning: page.busy === `save:${editor.conn?.uuid}`
                    enabled: page.busy === "" && (editor.method === "auto" || addressField.text.trim() !== "")
                    onClicked: {
                        const uuid = editor.conn.uuid, p = editor.prefix;
                        const dns = dnsField.text.split(/[\s,]+/).filter(x => x).join(",");
                        const args = ["modify", uuid, "ipv4.method", editor.method, "ipv4.dns", dns, "ipv4.ignore-auto-dns", dns ? "yes" : "no",
                                      "ipv6.method", editor.ipv6, "connection.metered", editor.metered,
                                      `${p}.cloned-mac-address`, editor.mac, `${p}.mtu`, mtuField.text.trim() || "0"];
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
