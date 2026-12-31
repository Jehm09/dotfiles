pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Date island: one line with today, what comes next and the pending tasks. A click opens the calendar,
// the tasks and the timers; it's remembered.
Item {
    id: root
    property int current: 0
    readonly property bool expanded: Config.options.sidebar.dateExpanded
    implicitHeight: expanded ? pagesArea.y + pagesArea.height : summary.height

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property string todayKey: Qt.formatDate(clock.date, "yyyy-MM-dd")
    readonly property string holiday: Holidays.on(todayKey)[0] ?? ""
    // Ongoing or next event, today or tomorrow
    readonly property var nextEvent: { clock.date; return CalendarEvents.upcoming(1, 2)[0] ?? null; }
    readonly property string nextText: {
        const ev = nextEvent;
        if (!ev) return "";
        const start = CalendarEvents.startOf(ev);
        if (start <= clock.date) return `${CalendarEvents.titleOf(ev)} ${ev.allDay ? "today" : "now"}`;
        const day = Qt.formatDate(start, "yyyy-MM-dd") === todayKey ? "" : Qt.formatDate(start, "dddd") + " ";
        return `${CalendarEvents.titleOf(ev)} ${day}${ev.allDay ? "" : Qt.formatTime(start, "hh:mm")}`.trim();
    }
    readonly property string tasksText: Todo.pending ? Todo.pending + (Todo.pending === 1 ? " task" : " tasks") : ""
    readonly property bool timerRunning: Timers.pomoRunning || Timers.swRunning
    function mmss(sec) { const m = Math.floor(sec / 60), x = Math.floor(sec % 60); return `${m}:${x < 10 ? "0" : ""}${x}`; }
    readonly property string timerText: Timers.pomoRunning ? mmss(Timers.pomoRemaining) : Timers.swRunning ? mmss(Timers.swElapsed / 1000) : ""

    Item {
        id: summary
        width: parent.width; height: Theme.s(40)
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: Config.options.sidebar.dateExpanded = !root.expanded }

        Icon { id: icon; anchors.verticalCenter: parent.verticalCenter; text: "calendar_month"; color: hover.hovered ? Theme.primary : Theme.text }
        Column {
            anchors { left: icon.right; leftMargin: Theme.s(12); right: timerChip.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            spacing: Theme.s(2)
            Label { width: parent.width; text: Qt.formatDate(clock.date, "dddd, MMMM d"); color: Theme.textHi; font.weight: Font.Medium }
            Label {
                width: parent.width
                text: [root.holiday, root.nextText, root.tasksText].filter(Boolean).join(" · ") || "Nothing planned"
                color: root.holiday ? Theme.error : Theme.textDim; font.pixelSize: Theme.s(12)
            }
        }
        Rectangle {
            id: timerChip
            anchors { right: arrow.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            width: root.timerRunning ? timerRow.implicitWidth + Theme.s(16) : 0; height: Theme.s(26)
            visible: root.timerRunning
            radius: height / 2
            color: Theme.primaryContainer
            Row {
                id: timerRow
                anchors.centerIn: parent
                spacing: Theme.s(4)
                Icon { text: "timer"; size: Theme.s(14); fill: true; color: Theme.textOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                Label { text: root.timerText; font.family: Theme.fontMono; font.pixelSize: Theme.s(11); color: Theme.textOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
            }
        }
        Icon {
            id: arrow
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: "expand_more"; color: hover.hovered ? Theme.textHi : Theme.textDim
            rotation: root.expanded ? 180 : 0
            Behavior on rotation { Anim { duration: 250 } }
        }
    }

    readonly property var pages: [
        { icon: "calendar_month", text: "Calendar" },
        { icon: "checklist", text: Todo.pending > 0 ? `To do · ${Todo.pending}` : "To do" },
        { icon: "timer", text: "Timer" }
    ]

    Rectangle {
        id: switcher
        anchors { top: summary.bottom; topMargin: Theme.s(10) }
        visible: root.expanded
        width: parent.width; height: Theme.s(30)
        radius: Theme.radiusControl
        color: Theme.layer3
        Rectangle {
            width: parent.width / 3 - Theme.s(4); height: parent.height - Theme.s(4)
            y: Theme.s(2)
            x: Theme.s(2) + root.current * parent.width / 3
            radius: Theme.radiusSmall
            color: Theme.layer4
            Behavior on x { Anim { duration: 280 } }
        }
        Row {
            anchors.fill: parent
            Repeater {
                model: root.pages
                delegate: Item {
                    required property var modelData
                    required property int index
                    width: switcher.width / 3; height: switcher.height
                    Row {
                        anchors.centerIn: parent
                        spacing: Theme.s(6)
                        Icon { text: modelData.icon; size: Theme.s(15); fill: index === root.current; color: index === root.current ? Theme.textHi : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: modelData.text; font.pixelSize: Theme.s(12); color: index === root.current ? Theme.textHi : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Rectangle {
                            visible: index === 2 && (Timers.pomoRunning || Timers.swRunning)
                            width: Theme.s(6); height: width; radius: width / 2; color: Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.current = index }
                }
            }
        }
    }

    Item {
        id: pagesArea
        anchors { top: switcher.bottom; left: parent.left; right: parent.right }
        height: calendar.implicitHeight
        visible: root.expanded
        component Page: Item {
            required property int pageIndex
            width: pagesArea.width; height: pagesArea.height
            x: (pageIndex - root.current) * Theme.s(40)
            opacity: pageIndex === root.current ? 1 : 0
            visible: opacity > 0
            Behavior on x { Anim { duration: 300 } }
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
        Page { pageIndex: 0; CalendarCard { id: calendar; width: parent.width; color: "transparent"; border.width: 0 } }
        Page { pageIndex: 1; TodoList { anchors { fill: parent; margins: Theme.s(8) } } }
        Page { pageIndex: 2; TimerPanel { anchors { fill: parent; margins: Theme.s(8) } } }
    }
}
