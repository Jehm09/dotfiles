pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Calendar: Evolution accounts and which calendars show (and in what color), sync,
// reminders and holidays.
Page {
    id: page
    title: "Calendar"
    description: "Events from your Evolution accounts, reminders and holidays. Shown in the panel of the date and the calendar window."
    readonly property var cal: Config.options.calendar
    property string editingColor: ""
    readonly property var swatches: ["#d50000", "#e67c73", "#f4511e", "#f6bf26", "#33b679", "#0b8043",
        "#039be5", "#3f51b5", "#7986cb", "#8e24aa", "#ad1457", "#616161"]
    readonly property var providerIcons: ({ google: "mail", microsoft365: "window", ews: "window", webdav: "cloud", local: "computer", contacts: "contacts" })

    function relativeTime(sec) {
        if (!sec) return "never";
        const minutes = Math.floor((Date.now() - sec) / 60000);   // ms
        if (minutes < 1) return "just now";
        if (minutes < 60) return `${minutes} min ago`;
        const hours = Math.floor(minutes / 60);
        return hours < 24 ? `${hours} h ago` : `${Math.floor(hours / 24)} d ago`;
    }

    // Is there a holidays API key in the keyring?
    property bool hasApiKey: false
    property bool editingKey: false
    property string keyError: ""
    property bool confirmRemove: false
    Process {
        id: keyCheck
        running: true
        command: ["bash", "-c", `${Paths.scripts}/keyring/try_lookup.sh 2>/dev/null`]
        stdout: StdioCollector { onStreamFinished: { try { page.hasApiKey = !!JSON.parse(text)?.holidays?.apiKey; } catch (e) { page.hasApiKey = false; } } }
    }
    // Saves (or deletes, with empty text) the key in the keyring; it goes through an env var, not argv
    function saveApiKey(value) {
        keyError = "";
        keySave.environment = { HOLIDAYS_API_KEY: value.trim() };
        keySave.running = true;
    }
    Process {
        id: keySave
        command: ["bash", "-c", `printf %s "$HOLIDAYS_API_KEY" | ${Paths.scripts}/keyring/set_field.sh holidays.apiKey`]
        stderr: StdioCollector { id: keySaveErr }
        onExited: code => {
            if (code !== 0) { page.keyError = keySaveErr.text.trim() || "Couldn't save the key"; return; }
            page.editingKey = false;
            keyField.text = "";
            keyCheck.running = true;
            Holidays.refreshCurrentYears();
        }
    }

    Section {
        icon: "account_circle"; title: "Accounts"
        actions: [
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Icon { visible: !CalendarEvents.syncing; text: "sync"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                Spinner { visible: CalendarEvents.syncing; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                Label { text: CalendarEvents.syncing ? "Syncing…" : "Sync now"; anchors.verticalCenter: parent.verticalCenter }
                onClicked: CalendarEvents.sync(true) },
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Icon { text: "open_in_new"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                Label { text: "Evolution"; anchors.verticalCenter: parent.verticalCenter }
                onClicked: Quickshell.execDetached(["evolution", "-c", "calendar"]) }
        ]
        Label {
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            topPadding: Theme.s(10); bottomPadding: Theme.s(6)
            color: Theme.textDim; font.pixelSize: Theme.s(12)
            text: "Accounts come from Evolution: add or remove them there (Edit → Accounts → Add → Collection Account), then Sync now. The shell only reads them."
        }
        Label {
            visible: CalendarEvents.accounts.length === 0
            topPadding: Theme.s(8); bottomPadding: Theme.s(14)
            text: "No calendars found. Add an account in Evolution."; color: Theme.textDim
        }
        Repeater {
            model: CalendarEvents.accounts
            delegate: Column {
                id: acc
                required property var modelData
                readonly property bool hasError: modelData.status === "error"
                width: parent.width
                bottomPadding: Theme.s(10)
                Item {
                    width: parent.width; height: Theme.s(54)
                    Rectangle {
                        id: pic
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.s(36); height: width; radius: width / 2
                        color: Theme.secondaryContainer
                        Icon { anchors.centerIn: parent; text: page.providerIcons[acc.modelData.provider] ?? "event"; size: Theme.s(19); color: Theme.textHi }
                    }
                    Column {
                        anchors { left: pic.right; leftMargin: Theme.s(12); right: parent.right; verticalCenter: parent.verticalCenter }
                        Label { width: parent.width; text: acc.modelData.email; color: Theme.textHi; font.weight: Font.Medium }
                        Label { width: parent.width; font.pixelSize: Theme.s(11.5); color: acc.hasError ? Theme.error : Theme.textDim
                            text: acc.hasError ? `Error: ${acc.modelData.error}` : `${acc.modelData.providerName ?? ""} · synced ${page.relativeTime(acc.modelData.lastSync)}` }
                    }
                }
                Repeater {
                    model: acc.modelData.calendars ?? []
                    delegate: Column {
                        id: row
                        required property var modelData
                        readonly property string key: `${acc.modelData.id}|${modelData.id}`
                        readonly property color shown: modelData.color || modelData.providerColor || Theme.primary
                        width: parent.width
                        Item {
                            width: parent.width; height: Theme.s(40)
                            Rectangle {
                                id: dot
                                x: Theme.s(48); anchors.verticalCenter: parent.verticalCenter
                                width: Theme.s(20); height: width; radius: width / 2
                                color: row.shown
                                opacity: row.modelData.enabled ? 1 : 0.4
                                MouseArea { id: dh; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: page.editingColor = page.editingColor === row.key ? "" : row.key }
                                ToolTipLabel { text: "Change color"; shown: dh.containsMouse }
                            }
                            Label {
                                anchors { left: dot.right; leftMargin: Theme.s(12); right: sw.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                                text: row.modelData.primary ? `${row.modelData.name}  ·  main` : row.modelData.name
                                color: row.modelData.enabled ? Theme.text : Theme.textDim
                            }
                            Switch {
                                id: sw
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                checked: row.modelData.enabled
                                onToggled: CalendarEvents.run(["set-calendar", acc.modelData.id, row.modelData.id, "--enabled", row.modelData.enabled ? "0" : "1"])
                            }
                        }
                        // Palette: a click applies the color; "auto" goes back to the provider's
                        Flow {
                            visible: page.editingColor === row.key
                            x: Theme.s(80); width: parent.width - x
                            spacing: Theme.s(6)
                            bottomPadding: Theme.s(8)
                            Repeater {
                                model: page.swatches
                                delegate: Rectangle {
                                    required property string modelData
                                    width: Theme.s(24); height: width; radius: width / 2; color: modelData
                                    Icon { anchors.centerIn: parent; visible: (row.modelData.color ?? "").toLowerCase() === parent.modelData; text: "check"; size: Theme.s(15); color: "white" }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { CalendarEvents.run(["set-calendar", acc.modelData.id, row.modelData.id, "--color", parent.modelData]); page.editingColor = ""; } }
                                }
                            }
                            BarButton { implicitHeight: Theme.s(24); padding: Theme.s(10); baseColor: Theme.layer2
                                Label { text: "Auto"; font.pixelSize: Theme.s(11.5) }
                                onClicked: { CalendarEvents.run(["set-calendar", acc.modelData.id, row.modelData.id, "--color", ""]); page.editingColor = ""; } }
                        }
                    }
                }
            }
        }
    }

    Section {
        icon: "notifications_active"; title: "Sync and reminders"
        SettingRow { divider: false; label: "Sync every"; description: "Also asks the servers for changes"
            ValueSlider { value: page.cal.syncMinutes; from: 5; to: 60; stepSize: 5; suffix: " min"; onMoved: v => page.cal.syncMinutes = v } }
        SettingRow { label: "Event reminders"; description: "A notification before each event with a start time, with a button to join the meeting"
            Switch { checked: page.cal.notify; onToggled: page.cal.notify = !page.cal.notify } }
        SettingRow { label: "Remind before"; visible: page.cal.notify
            ValueSlider { value: page.cal.notifyMinutes; from: 0; to: 60; stepSize: 5; suffix: " min"; onMoved: v => page.cal.notifyMinutes = v } }
    }

    Section {
        icon: "celebration"; title: "Holidays"
        SettingRow { divider: false; label: "Show holidays"; description: "From festivos.com.co, in red in the calendar"
            Switch { checked: page.cal.holidays; onToggled: page.cal.holidays = !page.cal.holidays } }
        SettingRow { label: "Refresh every"; visible: page.cal.holidays
            ValueSlider { value: page.cal.holidaysRefreshDays; from: 1; to: 30; stepSize: 1; suffix: " d"; onMoved: v => page.cal.holidaysRefreshDays = v } }
        SettingRow { label: "API key"; visible: page.cal.holidays
            description: page.keyError || (page.hasApiKey ? "Stored in the keyring" : "Missing — holidays can't be downloaded")
            Row {
                spacing: Theme.s(6)
                TextBox { id: keyField; visible: page.editingKey; implicitWidth: Theme.s(200); placeholder: "Paste the key"
                    error: page.keyError !== ""; input.echoMode: TextInput.Password
                    onAccepted: if (text.trim()) page.saveApiKey(text) }
                Label { visible: !page.editingKey; text: page.hasApiKey ? "••••••••" : "—"; color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); anchors.verticalCenter: parent.verticalCenter
                    baseColor: page.editingKey ? Theme.primary : Theme.layer2; enabled: !keySave.running
                    Label { text: page.editingKey ? "Save" : page.hasApiKey ? "Change" : "Add"; color: page.editingKey ? Theme.textOnPrimary : Theme.text }
                    onClicked: {
                        if (!page.editingKey) { page.editingKey = true; keyField.input.forceActiveFocus(); }
                        else if (keyField.text.trim()) page.saveApiKey(keyField.text);
                    } }
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); anchors.verticalCenter: parent.verticalCenter
                    visible: page.editingKey || page.hasApiKey; baseColor: Theme.layer2; enabled: !keySave.running
                    Label { text: page.editingKey ? "Cancel" : page.confirmRemove ? "Remove it?" : "Remove"; color: page.editingKey ? Theme.text : Theme.error }
                    onClicked: {
                        if (page.editingKey) { page.editingKey = false; keyField.text = ""; page.keyError = ""; }
                        else if (!page.confirmRemove) { page.confirmRemove = true; confirmReset.restart(); }
                        else { page.confirmRemove = false; page.saveApiKey(""); }
                    }
                    Timer { id: confirmReset; interval: 4000; onTriggered: page.confirmRemove = false } }
            } }
        SettingRow { label: "New Year fireworks"; description: "Over every screen at midnight on January 1st"
            Switch { checked: page.cal.newYearFireworks; onToggled: page.cal.newYearFireworks = !page.cal.newYearFireworks } }
    }
}
