pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// A list without boxes: each day with its forecast and only what it has. Days in a row with nothing but the routine become one line.
ListView {
    id: root
    property date from
    property string todayIso
    property string selectedIso
    property string expandedUid
    readonly property int span: 60        // days listed
    signal picked(date day)
    signal eventPicked(date day, string uid)

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    leftMargin: Theme.s(28); rightMargin: Theme.s(28); topMargin: Theme.s(8); bottomMargin: Theme.s(16)
    readonly property real rowW: width - leftMargin - rightMargin

    model: {
        const out = [], today = new Date(todayIso + "T00:00");
        for (let i = 0; i < span; i++) {
            const date = new Date(from.getFullYear(), from.getMonth(), from.getDate() + i), iso = CalendarEvents.isoDate(date);
            const events = CalendarEvents.eventsOn(iso).filter(ev => !CalendarEvents.isRoutine(ev)), holidays = Holidays.on(iso);
            const diff = Math.round((date - today) / 86400000);
            if (events.length || holidays.length || diff === 0) out.push({ date, iso, events, holidays, diff, days: 0 });
            else if (out.length && out[out.length - 1].days) { out[out.length - 1].days++; out[out.length - 1].last = date; }
            else out.push({ date, last: date, iso, days: 1 });
        }
        return out;
    }

    delegate: Item {
        id: row
        required property var modelData
        readonly property bool quiet: modelData.days > 0
        readonly property var forecast: Weather.daily.find(d => CalendarEvents.isoDate(d.date) === modelData.iso) ?? null
        width: root.rowW
        height: quiet ? Theme.s(40) : Math.max(Theme.s(74), list.implicitHeight + Theme.s(20))
        Rectangle { width: parent.width; height: 1; color: Theme.line }

        Row {
            visible: row.quiet
            x: Theme.s(84); anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.s(8)
            Icon { text: "more_horiz"; size: Theme.s(18); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.textDim; font.pixelSize: Theme.s(12)
                text: {
                    if (!row.quiet) return "";
                    const a = Qt.formatDateTime(row.modelData.date, "ddd d"), b = Qt.formatDateTime(row.modelData.last, "ddd d");
                    return (row.modelData.days > 1 ? `${a} – ${b}` : a) + " · nothing out of the routine";
                }
            }
        }

        MouseArea {
            id: dayArea
            visible: !row.quiet
            width: Theme.s(60); height: Theme.s(70); y: Theme.s(6)
            hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: root.picked(row.modelData.date)
            Label { id: dow; anchors.horizontalCenter: parent.horizontalCenter; y: Theme.s(2); text: Qt.formatDateTime(row.modelData.date, "ddd"); color: Theme.textDim; font.pixelSize: Theme.s(12) }
            Rectangle {
                readonly property bool isToday: row.modelData.iso === root.todayIso
                anchors { top: dow.bottom; topMargin: Theme.s(2); horizontalCenter: parent.horizontalCenter }
                width: Theme.s(42); height: width; radius: width / 2
                color: isToday ? Theme.primary : dayArea.containsMouse ? Theme.layer2 : "transparent"
                border.width: row.modelData.iso === root.selectedIso && !isToday ? Theme.s(1.5) : 0; border.color: Theme.primary
                Label { anchors.centerIn: parent; text: row.modelData.date.getDate(); font.pixelSize: Theme.s(22); font.weight: parent.isToday ? Font.DemiBold : Font.Normal
                    color: parent.isToday ? Theme.textOnPrimary : row.modelData.holidays?.length ? Theme.error : Theme.textHi }
            }
        }
        Column {
            id: list
            visible: !row.quiet
            x: Theme.s(76); y: Theme.s(10)
            width: parent.width - x - Theme.s(100)
            Label {
                leftPadding: Theme.s(8)
                text: {
                    const n = row.modelData.diff, when = n === 0 ? "Today" : n === 1 ? "Tomorrow" : n === -1 ? "Yesterday" : n < 0 ? `${-n} days ago` : n < 14 ? `in ${n} days` : `in ${Math.round(n / 7)} weeks`;
                    return [when, ...(row.modelData.holidays ?? [])].join(" · ");
                }
                color: row.modelData.holidays?.length ? Theme.error : Theme.textDim; font.pixelSize: Theme.s(12)
            }
            Repeater {
                model: row.modelData.events ?? []
                delegate: EventCard {
                    required property var modelData
                    ev: modelData
                    expanded: root.expandedUid === modelData.uid
                    onToggled: root.eventPicked(row.modelData.date, expanded ? "" : modelData.uid)
                }
            }
            Label { visible: !row.quiet && row.modelData.events.length === 0 && row.modelData.holidays.length === 0; leftPadding: Theme.s(8); topPadding: Theme.s(8); text: "Only the routine"; color: Theme.textDim }
        }
        Row {
            visible: !row.quiet && !!row.forecast
            anchors { right: parent.right; top: parent.top; topMargin: Theme.s(16) }
            spacing: Theme.s(6)
            WeatherIcon { name: row.forecast?.icon ?? "cloud"; size: Theme.s(20); anchors.verticalCenter: parent.verticalCenter }
            Label { text: (row.forecast?.max ?? 0) + "°"; color: Theme.textHi; anchors.verticalCenter: parent.verticalCenter }
            Label { text: (row.forecast?.min ?? 0) + "°"; color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
