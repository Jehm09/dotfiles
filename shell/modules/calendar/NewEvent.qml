pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.modules.settings.widgets
import qs.services

// New event: what, when and in which calendar. Evolution sends it to the account (scripts/calendar/calendar_sync.py create).
Modal {
    id: root
    icon: "event"; title: "New event"
    subtitle: Qt.formatDateTime(date, "dddd, MMMM d")
    cardWidth: Theme.s(600)
    signal created(date day)

    property date date: new Date()
    property date month: new Date(date.getFullYear(), date.getMonth(), 1)
    property bool allDay: false
    property int from: 540              // minutes from midnight
    property int to: 600
    property string calendar: ""
    property string error: ""
    readonly property var writable: {
        const out = [];
        for (const a of CalendarEvents.accounts)
            for (const c of a.calendars)
                if (c.enabled && c.writable) out.push({ value: c.id, label: c.name.split("@")[0], hint: c.name === a.email ? "" : a.email.split("@")[0] });
        return out;
    }
    readonly property bool ready: name.text.trim() !== "" && calendar !== "" && !CalendarEvents.saving

    // hour < 0: the next full hour
    function start(day, hour) {
        name.text = ""; place.text = ""; error = ""; allDay = false;
        date = day; month = new Date(day.getFullYear(), day.getMonth(), 1);
        from = Math.min(23, hour < 0 ? new Date().getHours() + 1 : hour) * 60;
        to = Math.min(1439, from + 60);
        if (!writable.some(c => c.value === calendar)) calendar = writable[0]?.value ?? "";
        open = true;
        name.input.forceActiveFocus();
    }
    function clockOf(minutes) { return `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`; }
    function save() {
        if (!ready) return;
        error = "";
        const iso = CalendarEvents.isoDate(date), next = CalendarEvents.isoDate(new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1));
        CalendarEvents.create(calendar, name.text.trim(), allDay ? iso : `${iso}T${clockOf(from)}`, allDay ? next : `${iso}T${clockOf(to)}`, place.text.trim());
    }
    Connections {
        target: CalendarEvents
        enabled: root.open
        function onCreated() { root.close(); root.created(root.date); }
        function onCreateFailed(message) { root.error = message; }
    }

    TextBox { id: name; width: parent.width; implicitHeight: Theme.s(38); placeholder: "What is it?"; input.font.pixelSize: Theme.s(14); onAccepted: root.save() }

    Row {
        width: parent.width
        spacing: Theme.s(24)
        Column {
            id: picker
            width: Theme.s(232)
            spacing: Theme.s(4)
            Item {
                width: parent.width; height: Theme.s(28)
                Label { x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDateTime(root.month, "MMMM yyyy"); color: Theme.textHi; font.weight: Font.Medium }
                Row {
                    anchors.right: parent.right
                    BarButton { implicitWidth: Theme.s(28); implicitHeight: Theme.s(28); tooltip: "Previous month"; Icon { text: "chevron_left"; size: Theme.s(18) }
                        onClicked: root.month = new Date(root.month.getFullYear(), root.month.getMonth() - 1, 1) }
                    BarButton { implicitWidth: Theme.s(28); implicitHeight: Theme.s(28); tooltip: "Next month"; Icon { text: "chevron_right"; size: Theme.s(18) }
                        onClicked: root.month = new Date(root.month.getFullYear(), root.month.getMonth() + 1, 1) }
                }
            }
            Grid {
                columns: 7
                Repeater {
                    model: 42
                    delegate: Rectangle {
                        id: cell
                        required property int index
                        readonly property date day: new Date(root.month.getFullYear(), root.month.getMonth(), 1 - (root.month.getDay() + 6) % 7 + index)
                        readonly property bool chosen: CalendarEvents.isoDate(day) === CalendarEvents.isoDate(root.date)
                        width: Math.floor(picker.width / 7); height: Theme.s(28)
                        radius: height / 2
                        color: chosen ? Theme.primary : cellArea.containsMouse ? Theme.layer3 : "transparent"
                        Label { anchors.centerIn: parent; text: cell.day.getDate(); font.pixelSize: Theme.s(12)
                            opacity: cell.day.getMonth() === root.month.getMonth() || cell.chosen ? 1 : 0.4
                            color: cell.chosen ? Theme.textOnPrimary : Holidays.on(CalendarEvents.isoDate(cell.day)).length ? Theme.error : Theme.text }
                        MouseArea { id: cellArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.date = cell.day }
                    }
                }
            }
        }
        Column {
            id: fields
            width: parent.width - picker.width - parent.spacing
            spacing: Theme.s(12)
            Item {
                width: parent.width; height: Theme.s(28)
                Label { anchors.verticalCenter: parent.verticalCenter; text: "All day" }
                Switch { anchors { right: parent.right; verticalCenter: parent.verticalCenter } checked: root.allDay; onToggled: root.allDay = !root.allDay }
            }
            Row {
                width: parent.width
                spacing: Theme.s(8)
                enabled: !root.allDay; opacity: enabled ? 1 : 0.4
                Dropdown {
                    id: fromBox
                    minWidth: 0; width: (parent.width - dash.width - parent.spacing * 2) / 2
                    options: Array.from({ length: 96 }, (_, i) => ({ value: i * 15, label: root.clockOf(i * 15) })); value: root.from
                    onPicked: v => { root.to = Math.min(1439, v + root.to - root.from); root.from = v; }     // keeps the length
                }
                Label { id: dash; anchors.verticalCenter: parent.verticalCenter; text: "–"; color: Theme.textDim }
                Dropdown {
                    minWidth: 0; width: fromBox.width
                    options: {
                        const out = [];
                        for (let m = root.from + 15; m <= 1440; m += 15) {
                            const n = m - root.from, value = Math.min(1439, m);
                            out.push({ value, label: root.clockOf(value), hint: n < 60 ? `${n} min` : `${n / 60} h` });
                        }
                        return out;
                    }
                    value: root.to
                    onPicked: v => root.to = v
                }
            }
            Dropdown { minWidth: 0; width: parent.width; icon: "calendar_month"; options: root.writable; value: root.calendar; onPicked: v => root.calendar = v }
            TextBox { id: place; width: parent.width; icon: "location_on"; placeholder: "Place or link (optional)"; onAccepted: root.save() }
        }
    }
    Item {
        width: parent.width; height: Theme.s(34)
        Label {
            anchors { left: parent.left; right: buttons.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
            text: root.error || (root.writable.length ? "" : "No calendar accepts new events: add an account in Evolution and sync")
            color: root.error ? Theme.error : Theme.textDim; font.pixelSize: Theme.s(12); wrapMode: Text.WordWrap; maximumLineCount: 2
        }
        Row {
            id: buttons
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: Theme.s(8)
            ActionButton { text: "Cancel"; onClicked: root.close() }
            ActionButton { text: "Save"; icon: "check"; primary: true; enabled: root.ready; spinning: CalendarEvents.saving; onClicked: root.save() }
        }
    }
}
