pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// The week with real hours: free gaps are visible and a line marks now. All-day events go over the hours; the routine is dimmed.
// A click on a free spot starts a new event at that time.
Item {
    id: root
    property date monday
    property string selectedIso
    property string todayIso
    property date now
    signal picked(date day)
    signal eventPicked(date day, string uid)
    signal slotPicked(date day, int hour)

    readonly property real gutter: Theme.s(56)
    readonly property real dayW: (width - gutter) / 7
    readonly property real hourH: Theme.s(46)
    readonly property var days: Array.from({ length: 7 }, (_, i) => {
        const date = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + i), iso = CalendarEvents.isoDate(date);
        const events = CalendarEvents.eventsOn(iso), whole = ev => ev.allDay || CalendarEvents.endOf(ev) - CalendarEvents.startOf(ev) >= 86400000;
        return { date, iso, holidays: Holidays.on(iso), allDay: events.filter(whole), timed: lanes(events.filter(ev => !whole(ev)), date) };
    })
    readonly property int allDayRows: Math.min(3, Math.max(0, ...days.map(d => d.allDay.length + d.holidays.length)))

    // Events that overlap share the width: each takes the first free lane of its group
    function lanes(events, date) {
        const midnight = date.getTime(), out = [];
        let group = [], groupEnd = -1;
        const close = () => { const n = Math.max(1, ...group.map(e => e.lane + 1)); for (const e of group) e.of = n; group = []; };
        for (const ev of events) {
            const from = Math.max(0, (CalendarEvents.startOf(ev) - midnight) / 3600000), to = Math.min(24, (CalendarEvents.endOf(ev) - midnight) / 3600000);
            const e = { ev, from, to: Math.max(to, from + 0.45), lane: 0, of: 1 };      // at least one line of text
            if (from >= groupEnd) { close(); groupEnd = -1; }
            while (group.some(o => o.lane === e.lane && o.to > from)) e.lane++;
            group.push(e); out.push(e);
            groupEnd = Math.max(groupEnd, e.to);
        }
        close();
        return out;
    }

    Item {
        id: head
        width: parent.width
        height: Theme.s(84) + (root.allDayRows ? root.allDayRows * Theme.s(25) + Theme.s(6) : 0)
        Repeater {
            model: root.days
            delegate: Item {
                id: day
                required property var modelData
                required property int index
                readonly property bool isToday: modelData.iso === root.todayIso
                readonly property var forecast: Weather.daily.find(d => CalendarEvents.isoDate(d.date) === modelData.iso) ?? null
                readonly property var holidays: modelData.holidays
                x: root.gutter + index * root.dayW; width: root.dayW; height: head.height
                MouseArea { id: dayArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.picked(day.modelData.date) }
                Column {
                    y: Theme.s(8); width: parent.width
                    spacing: Theme.s(2)
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(day.modelData.date, "ddd"); color: Theme.textDim; font.pixelSize: Theme.s(12) }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Theme.s(32); height: width; radius: width / 2
                        color: day.isToday ? Theme.primary : dayArea.containsMouse ? Theme.layer2 : "transparent"
                        border.width: day.modelData.iso === root.selectedIso && !day.isToday ? Theme.s(1.5) : 0; border.color: Theme.primary
                        Label { anchors.centerIn: parent; text: day.modelData.date.getDate(); font.pixelSize: Theme.s(17); font.weight: day.isToday ? Font.DemiBold : Font.Normal
                            color: day.isToday ? Theme.textOnPrimary : day.holidays.length ? Theme.error : Theme.textHi }
                    }
                    Row {
                        visible: !!day.forecast
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.s(4)
                        WeatherIcon { name: day.forecast?.icon ?? "cloud"; size: Theme.s(15); anchors.verticalCenter: parent.verticalCenter }
                        Label { text: (day.forecast?.max ?? 0) + "°"; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                    }
                }
                Column {
                    x: Theme.s(3); y: Theme.s(84)
                    width: parent.width - x * 2
                    spacing: Theme.s(3)
                    // At most 3 rows, the holiday included
                    readonly property int room: 3 - day.holidays.length
                    readonly property int shown: day.modelData.allDay.length > room ? Math.max(0, room - 1) : day.modelData.allDay.length
                    Repeater {
                        model: day.holidays
                        delegate: Label { required property string modelData; width: root.dayW - Theme.s(6); height: Theme.s(22); leftPadding: Theme.s(7); verticalAlignment: Text.AlignVCenter; text: modelData; color: Theme.error; font.pixelSize: Theme.s(11.5) }
                    }
                    Repeater {
                        model: day.modelData.allDay.slice(0, parent.shown)
                        delegate: EventBlock { required property var modelData; width: root.dayW - Theme.s(6); height: Theme.s(22); ev: modelData; withTime: false
                            onClicked: root.eventPicked(day.modelData.date, modelData.uid) }
                    }
                    Label { visible: day.modelData.allDay.length > parent.shown; leftPadding: Theme.s(6); text: `+${day.modelData.allDay.length - parent.shown} more`; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                }
            }
        }
        Label { visible: root.allDayRows > 0; x: Theme.s(10); y: Theme.s(88); text: "all day"; color: Theme.textDim; font.pixelSize: Theme.s(11) }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
    }

    Flickable {
        id: hours
        anchors { top: head.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        contentHeight: root.hourH * 24
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Component.onCompleted: contentY = root.hourH * 7      // the day starts at 7; earlier hours are a scroll away

        Repeater {
            model: 24
            delegate: Item {
                id: hourRow
                required property int index
                y: index * root.hourH; width: hours.width; height: root.hourH
                Rectangle { visible: hourRow.index > 0; width: parent.width; height: 1; color: Theme.line }
                Label { x: Theme.s(10); y: Theme.s(3); text: String(hourRow.index).padStart(2, "0") + ":00"; color: Theme.textDim; font.pixelSize: Theme.s(11) }
            }
        }
        MouseArea {
            id: slots
            x: root.gutter; width: hours.width - x; height: hours.contentHeight
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            readonly property int day: Math.max(0, Math.min(6, Math.floor(mouseX / root.dayW)))
            readonly property int hour: Math.max(0, Math.min(23, Math.floor(mouseY / root.hourH)))
            onClicked: root.slotPicked(root.days[day].date, hour)
            Rectangle {
                visible: slots.containsMouse
                x: slots.day * root.dayW + Theme.s(3); y: slots.hour * root.hourH + Theme.s(2)
                width: root.dayW - Theme.s(6); height: root.hourH - Theme.s(3)
                radius: Theme.radiusSmall; color: Theme.layer2
                Icon { anchors.centerIn: parent; text: "add"; size: Theme.s(16); color: Theme.textDim }
            }
        }
        Repeater {
            model: root.days
            delegate: Item {
                id: column
                required property var modelData
                required property int index
                x: root.gutter + index * root.dayW; width: root.dayW; height: hours.contentHeight
                Rectangle { width: 1; height: parent.height; color: Theme.line }
                Repeater {
                    model: column.modelData.timed
                    delegate: EventBlock {
                        required property var modelData
                        readonly property real laneW: (column.width - Theme.s(5)) / modelData.of
                        x: Theme.s(3) + modelData.lane * laneW; width: laneW - Theme.s(2)
                        y: modelData.from * root.hourH + Theme.s(2); height: (modelData.to - modelData.from) * root.hourH - Theme.s(3)
                        ev: modelData.ev
                        onClicked: root.eventPicked(column.modelData.date, modelData.ev.uid)
                    }
                }
                // Now
                Rectangle {
                    visible: column.modelData.iso === root.todayIso
                    y: (root.now.getHours() + root.now.getMinutes() / 60) * root.hourH - height / 2
                    width: parent.width; height: Theme.s(2); color: Theme.error
                    Rectangle { x: -width / 2; anchors.verticalCenter: parent.verticalCenter; width: Theme.s(8); height: width; radius: width / 2; color: Theme.error }
                }
            }
        }
    }
}
