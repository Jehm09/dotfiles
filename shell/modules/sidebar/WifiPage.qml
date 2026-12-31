import QtQuick
import Quickshell
import Quickshell.Networking
import qs.common
import qs.common.widgets

// Wi-Fi networks: the connected one on top, then by signal. Unknown secured ones ask for the password right there.
DetailPage {
    id: root
    settingsPage: "network"
    title: "Wi-Fi"
    readonly property var dev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    enabledState: Networking.wifiEnabled
    busy: rescanning.running
    refreshable: true
    // Counted, not list.contentHeight: that one grows while the rows get built, and the panel with it
    bodyHeight: Math.max(Theme.s(80), networks.length * Theme.s(46) + (asking ? Theme.s(44) : 0))
    onToggleEnabled: Networking.wifiEnabled = !Networking.wifiEnabled
    onRefresh: { Quickshell.execDetached(["nmcli", "device", "wifi", "rescan"]); rescanning.restart(); }
    Timer { id: rescanning; interval: 4000 }
    property string asking: ""          // network being asked for its password

    // Scan only while the page is visible. Done through a binding (not onVisibleChanged): if the
    // page is born visible, the change never arrives and it didn't scan
    // and once the panel is in place: turning it on and its first results cost a ~45 ms frame
    property bool settled: false
    Timer { running: true; interval: Theme.ms(300) + 200; onTriggered: root.settled = true }
    readonly property bool wantScan: settled && visible && Networking.wifiEnabled && !!dev
    onWantScanChanged: if (dev) dev.scannerEnabled = wantScan
    Component.onDestruction: if (dev) dev.scannerEnabled = false      // closed with its panel: `visible` never changes

    // Recent failures per network ({ name: { text, t } }), 6 s. Kept in the page: the list reorders and rows get recreated
    property var failures: ({})
    function setFailure(name, text) {
        const f = Object.assign({}, failures);
        if (text) f[name] = { text: text, t: Date.now() }; else delete f[name];
        failures = f;
    }
    function failText(reason) {
        return reason === ConnectionFailReason.NoSecrets ? "Failed · wrong or missing password"
            : reason === ConnectionFailReason.WifiAuthTimeout ? "Failed · authentication timed out"
            : reason === ConnectionFailReason.WifiNetworkLost ? "Failed · network out of range"
            : "Failed to connect";
    }
    Timer {
        interval: 1000; repeat: true
        running: Object.keys(root.failures).length > 0
        onTriggered: { for (const [name, f] of Object.entries(root.failures)) if (Date.now() - f.t > 6000) root.setFailure(name, ""); }
    }

    readonly property var networks: (dev?.networks.values ?? []).filter(n => n.name)
        .sort((a, b) => (b.connected - a.connected) || (b.signalStrength - a.signalStrength))

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        spacing: Theme.s(2)
        // ScriptModel: every signal change gives a new array, and with it as is the whole list was rebuilt
        model: ScriptModel { values: root.networks }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool secured: modelData.security !== WifiSecurityType.Open && modelData.security !== WifiSecurityType.Owe
            readonly property bool asking: root.asking === modelData.name
            readonly property var failure: root.failures[modelData.name] ?? null
            readonly property bool working: modelData.stateChanging
            Connections {
                target: row.modelData
                function onConnectionFailed(reason) { root.setFailure(row.modelData.name, root.failText(reason)); }
                function onStateChangingChanged() { if (row.modelData.stateChanging) root.setFailure(row.modelData.name, ""); }
            }
            width: list.width
            height: Theme.s(44) + (asking ? Theme.s(44) : 0)
            radius: Theme.radiusControl
            color: modelData.connected ? Theme.primaryContainer : hov.hovered ? Theme.layer3 : "transparent"
            Behavior on height { Anim { duration: Theme.ms(250) } }
            clip: true
            HoverHandler { id: hov }

            Item {
                width: parent.width; height: Theme.s(44)
                Icon {
                    id: sig
                    x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
                    readonly property real s: row.modelData.signalStrength
                    text: s > 0.75 ? "network_wifi" : s > 0.5 ? "network_wifi_3_bar" : s > 0.25 ? "network_wifi_2_bar" : "network_wifi_1_bar"
                    fill: true
                    color: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.text
                }
                Column {
                    anchors { left: sig.right; leftMargin: Theme.s(10); right: busySpin.visible ? busySpin.left : lock.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                    Label { width: parent.width; text: row.modelData.name; color: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.text; font.weight: row.modelData.connected ? Font.Medium : Font.Normal }
                    Label {
                        visible: text !== ""; width: parent.width; font.pixelSize: Theme.s(11)
                        color: row.failure ? Theme.error : row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.textDim
                        text: row.working ? (row.modelData.connected || row.modelData.state === ConnectionState.Disconnecting ? "Disconnecting…" : "Connecting…")
                            : row.failure ? row.failure.text
                            : row.modelData.connected ? "Connected" : row.modelData.known ? "Saved" : ""
                    }
                }
                Icon { id: lock; anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    visible: row.secured && !row.working; text: "lock"; size: Theme.s(15); color: Theme.textDim }
                Spinner {
                    id: busySpin
                    visible: row.working
                    anchors { right: parent.right; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                    size: Theme.s(16); color: row.modelData.connected ? Theme.textOnPrimaryContainer : Theme.primary
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    enabled: !row.working
                    onClicked: {
                        const n = row.modelData;
                        if (n.connected) n.disconnect();
                        else if (n.known || !row.secured) n.connect();
                        else { root.asking = n.name; pass.forceActiveFocus(); }
                    }
                }
            }
            Rectangle {
                visible: row.asking
                y: Theme.s(44); x: Theme.s(10)
                width: parent.width - Theme.s(20); height: Theme.s(34)
                radius: Theme.radiusControl
                color: Theme.layer2
                border.width: 1; border.color: pass.activeFocus ? Theme.primary : Theme.outlineDim
                TextInput {
                    id: pass
                    anchors { fill: parent; leftMargin: Theme.s(10); rightMargin: Theme.s(10) }
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: TextInput.Password
                    color: Theme.text
                    font.family: Theme.font; font.pixelSize: Theme.textSize
                    onAccepted: { row.modelData.connectWithPsk(text); text = ""; root.asking = ""; }
                    Keys.onEscapePressed: { text = ""; root.asking = ""; }
                    Label { visible: !parent.text; anchors.verticalCenter: parent.verticalCenter; text: "Password, then Enter"; color: Theme.outline }
                }
            }
        }
        Label { anchors.centerIn: parent; visible: list.count === 0; text: Networking.wifiEnabled ? "Searching…" : "Wi-Fi is off"; color: Theme.outline }
    }
}
