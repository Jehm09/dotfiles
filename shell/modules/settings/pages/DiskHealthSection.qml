pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Settings → Disks, top part: health (SMART) of each disk (services/DiskHealth.qml). If the system service
// that reads it is missing, offers to install it with the password, on the same page.
Column {
    id: root
    readonly property bool isSection: true      // listed in "On this page"
    readonly property string title: "Health"
    width: parent?.width ?? 0
    spacing: Theme.s(8)

    readonly property var states: ({
        ok: { text: "Healthy", icon: "check_circle", tone: Theme.ok },
        watch: { text: "Watch it", icon: "error", tone: Theme.warn },
        failing: { text: "Failing", icon: "warning", tone: Theme.error } })
    // The way manufacturers say it: base 1000
    function tb(bytes) { const t = bytes / 1e12; return t >= 10 ? `${Math.round(t)} TB` : t >= 1 ? `${t.toFixed(1).replace(/\.0$/, "")} TB` : `${Math.round(bytes / 1e9)} GB`; }
    function when(ms) {
        if (!ms) return "Never";
        const d = new Date(ms), days = Math.round((new Date().setHours(0, 0, 0, 0) - new Date(ms).setHours(0, 0, 0, 0)) / 86400000);
        return (days === 0 ? "Today" : days === 1 ? "Yesterday" : Qt.locale().toString(d, "d MMM")) + " " + Qt.formatTime(d, "HH:mm");
    }
    function speed(mbs) { return mbs > 0 ? num(mbs) + " MB/s" : ""; }
    function num(n) { return Number(n).toLocaleString(Qt.locale("en_US"), "f", 0).replace(/,/g, " "); }

    property bool asking: false
    function submit() {
        if (DiskHealth.installing || pass.text.length === 0) return;
        const pw = pass.text;
        pass.text = "";
        DiskHealth.setInstalled(!DiskHealth.installed, pw);
    }
    Connections { target: DiskHealth; function onInstalledChanged() { root.asking = false; } }
    Component.onCompleted: DiskHealth.refreshRoles()

    GroupTitle { text: "Health" }

    Label {
        visible: DiskHealth.installed && DiskHealth.drives.length === 0
        text: DiskHealth.checking ? "Reading the drives…" : "No health data yet"
        color: Theme.textDim
    }

    // ---- one card per disk ----
    Repeater {
        model: DiskHealth.installed ? DiskHealth.drives : []
        Rectangle {
            id: card
            required property var modelData
            readonly property var speeds: DiskHealth.speedOf(modelData)
            readonly property var st: root.states[modelData.state] ?? root.states.ok
            width: root.width
            implicitHeight: Theme.s(96)
            radius: Theme.radiusCard
            color: Theme.layer1
            border.width: 1; border.color: Theme.line

            Rectangle {
                id: tile
                x: Theme.s(14); anchors.verticalCenter: parent.verticalCenter
                width: Theme.s(38); height: width; radius: Theme.s(10)
                color: Qt.rgba(card.st.tone.r, card.st.tone.g, card.st.tone.b, 0.14)
                Icon { anchors.centerIn: parent; text: "hard_drive"; size: Theme.s(20); color: card.st.tone }
            }
            Column {
                anchors { left: tile.right; leftMargin: Theme.s(14); right: status.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                spacing: Theme.s(1)
                Label { width: parent.width; text: `${card.modelData.model.replace(/\s*\d+(\.\d+)?\s*[TG]B$/i, "")} · ${root.tb(card.modelData.bytes)}`; color: Theme.textHi; font.weight: Font.Medium }
                Label { width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(12)
                    text: [DiskHealth.nameOf(card.modelData).replace(/n1$/, ""), DiskHealth.speedOf(card.modelData).link, DiskHealth.roleOf(card.modelData)].filter(s => s).join(" · ") }
                Row {
                    topPadding: Theme.s(6)
                    spacing: Theme.s(20)
                    Repeater {
                        model: [
                            { k: "Used life", v: card.modelData.used === null || card.modelData.used === undefined ? "—" : card.modelData.used + " %" },
                            { k: "Written", v: root.tb(card.modelData.written ?? 0) },
                            { k: "Powered on", v: root.num(card.modelData.hours ?? 0) + " h" },
                            { k: "Errors", v: card.modelData.newErrors > 0 ? `${card.modelData.newErrors} new` : root.num(card.modelData.errors ?? 0),
                              warn: card.modelData.newErrors > 0 },
                            // The maker's figures; for a model that isn't listed, what its connection allows
                            { k: "Max read", v: root.speed(card.speeds.read) },
                            { k: "Max write", v: root.speed(card.speeds.write) },
                            { k: "Connection limit", v: root.speed(card.speeds.read ? 0 : card.speeds.linkMax) }
                        ].filter(m => m.v !== "")
                        Column {
                            required property var modelData
                            Label { text: modelData.k; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                            Label { text: modelData.v; color: modelData.warn ? Theme.warn : Theme.textHi; font.pixelSize: Theme.s(13.5); font.weight: Font.Medium }
                        }
                    }
                }
            }
            Row {
                id: status
                anchors { right: parent.right; rightMargin: Theme.s(16); verticalCenter: parent.verticalCenter }
                spacing: Theme.s(6)
                Icon { text: card.st.icon; size: Theme.s(17); color: card.st.tone; anchors.verticalCenter: parent.verticalCenter }
                Label { text: card.st.text; color: card.st.tone; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    // The service turns on/off like Cleanup's package hook: switch + password in the same section
    Section {
        SettingRow { divider: false; label: "Check drive health"
            description: DiskHealth.installed ? "A small system service reads it once a day and at every boot. Turning it off asks for your password"
                : "Reading it needs root, so a small system service does it once a day and at every boot. Turning it on asks for your password"
            Switch { checked: DiskHealth.installed !== root.asking; enabled: !DiskHealth.installing
                onToggled: { root.asking = !root.asking; DiskHealth.installError = ""; if (root.asking) pass.input.forceActiveFocus(); } } }
        Row {
            visible: root.asking
            bottomPadding: Theme.s(10)
            spacing: Theme.s(6)
            TextBox {
                id: pass
                width: Theme.s(280)
                placeholder: "Password for sudo"
                input.echoMode: TextInput.Password
                enabled: !DiskHealth.installing
                error: DiskHealth.installError !== ""
                onAccepted: root.submit()
                input.Keys.onEscapePressed: root.asking = false
            }
            ActionButton { text: "Cancel"; onClicked: root.asking = false }
            ActionButton { primary: true; enabled: !DiskHealth.installing; onClicked: root.submit()
                text: DiskHealth.installing ? "Working…" : DiskHealth.installed ? "Turn off" : "Turn on" }
            Label { visible: DiskHealth.installError !== ""; text: DiskHealth.installError; color: Theme.error; anchors.verticalCenter: parent.verticalCenter }
        }
        SettingRow { visible: DiskHealth.installed; label: "Warn me"; description: "A notification when a drive reports errors, runs low on spare blocks or passes 80 % of its life"
            Switch { checked: Config.options.disks.warn; onToggled: Config.options.disks.warn = !Config.options.disks.warn } }
        SettingRow {
            visible: DiskHealth.installed
            label: "Last checked"
            description: root.when(DiskHealth.checked)
            ActionButton { icon: "refresh"; text: DiskHealth.checking ? "Checking…" : "Check now"; spinning: DiskHealth.checking
                enabled: !DiskHealth.checking; onClicked: DiskHealth.checkNow() }
        }
    }
}
