pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Next events that aren't part of the routine; a click opens them in the calendar window.
Column {
    id: root
    property int limit: 4
    spacing: Theme.s(4)
    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property var events: { clock.date; return CalendarEvents.upcoming(200, 60).filter(ev => !CalendarEvents.isRoutine(ev)).slice(0, limit); }
    function when(ev) {
        const start = CalendarEvents.startOf(ev);
        if (start <= clock.date) return ev.allDay ? "Today" : "Now";
        const days = Math.round((new Date(start.getFullYear(), start.getMonth(), start.getDate()) - new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())) / 86400000);
        const day = days === 0 ? "Today" : days === 1 ? "Tomorrow" : Qt.formatDate(start, "ddd, MMM d");
        return ev.allDay ? day : `${day} · ${Qt.formatTime(start, "hh:mm")}`;
    }

    Label { text: "Coming up"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold; bottomPadding: Theme.s(4) }
    Label { visible: root.events.length === 0; text: "Nothing in the next weeks"; color: Theme.textDim }
    Repeater {
        model: root.events
        delegate: Rectangle {
            id: row
            required property var modelData
            width: root.width; height: Theme.s(34)
            radius: Theme.radiusSmall
            color: hover.containsMouse ? Theme.layer3 : "transparent"
            Rectangle { id: mark; anchors.verticalCenter: parent.verticalCenter; width: Theme.s(4); height: Theme.s(26); radius: width / 2; color: CalendarEvents.colorOf(row.modelData) }
            Label { anchors { left: mark.right; leftMargin: Theme.s(10); right: time.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                text: CalendarEvents.titleOf(row.modelData); color: Theme.textHi }
            Label { id: time; anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                text: root.when(row.modelData); color: Theme.textDim; font.pixelSize: Theme.s(12) }
            MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { CalendarEvents.openWindow(CalendarEvents.isoDate(CalendarEvents.startOf(row.modelData))); GlobalState.sidebarOpen = false; } }
        }
    }
}
