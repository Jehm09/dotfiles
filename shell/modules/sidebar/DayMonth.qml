pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// The chosen day in big with its events, next to the month. Days with something out of the routine are bold: a daily meeting
// marks every day and says nothing. Always 6 rows, so it doesn't resize; double click opens the calendar window.
Item {
    id: root
    implicitHeight: monthCol.implicitHeight

    SystemClock { id: clock; precision: SystemClock.Hours }
    readonly property string todayKey: Qt.formatDateTime(clock.date, "yyyy-MM-dd")
    property int offset: 0                    // months from the current one
    property string selected: ""              // "" = today
    readonly property string selectedKey: selected || todayKey
    readonly property date selectedDate: { const [y, m, d] = selectedKey.split("-").map(Number); return new Date(y, m - 1, d); }
    readonly property date month: new Date(clock.date.getFullYear(), clock.date.getMonth() + offset, 1)
    function reset() { offset = 0; selected = ""; }
    function openWindow(key) { CalendarEvents.openWindow(key); GlobalState.panel = ""; }
    onMonthChanged: { Holidays.ensureYear(month.getFullYear()); Holidays.ensureYear(month.getFullYear() + 1); }
    Component.onCompleted: Holidays.ensureYear(month.getFullYear())

    // 42 days from the Monday of the week of the 1st
    readonly property var cells: {
        const first = new Date(month), startDow = (first.getDay() + 6) % 7, out = [];
        for (let i = 0; i < 42; i++) out.push(new Date(first.getFullYear(), first.getMonth(), 1 - startDow + i));
        return out;
    }

    Item {
        id: day
        width: Theme.s(112); height: parent.height
        Column {
            width: parent.width
            Label { width: parent.width; text: Qt.formatDateTime(root.selectedDate, "dddd").toUpperCase()
                // Red only on holidays, same as in the month
                color: Holidays.on(root.selectedKey).length ? Theme.error : Theme.textDim; font.pixelSize: Theme.s(12); font.weight: Font.DemiBold }
            Label { text: root.selectedDate.getDate(); color: Theme.textHi; font.pixelSize: Theme.s(60); font.weight: Font.Light; lineHeight: 0.9 }
        }
        Column {
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: Theme.s(8)
            readonly property var entries: [
                ...Holidays.on(root.selectedKey).map(name => ({ title: name, time: "Holiday", color: Theme.error })),
                ...CalendarEvents.eventsOn(root.selectedKey).map(ev => ({ title: CalendarEvents.titleOf(ev), color: CalendarEvents.colorOf(ev),
                    time: ev.allDay ? "All day" : Qt.formatTime(CalendarEvents.startOf(ev), "hh:mm") }))]
            Repeater {
                model: parent.entries.slice(0, 3)
                delegate: Item {
                    id: entry
                    required property var modelData
                    width: day.width; height: Theme.s(30)
                    Rectangle { width: Theme.s(3); height: parent.height; radius: width / 2; color: entry.modelData.color }
                    Column {
                        x: Theme.s(10); width: parent.width - x
                        anchors.verticalCenter: parent.verticalCenter
                        Label { width: parent.width; text: entry.modelData.title; color: Theme.textHi; font.pixelSize: Theme.s(12) }
                        Label { width: parent.width; text: entry.modelData.time; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                    }
                }
            }
            Label { visible: parent.entries.length !== 0 && parent.entries.length > 3; text: `+${parent.entries.length - 3} more`; color: Theme.textDim; font.pixelSize: Theme.s(11) }
            Label { visible: parent.entries.length === 0; text: "Nothing planned"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
        }
    }

    // Not a WheelHandler: it doesn't get the real mouse wheel on Wayland. One month per notch, also with fine wheels
    MouseArea {
        anchors.fill: monthCol
        property real turned: 0
        onWheel: ev => {
            turned += ev.angleDelta.y;
            const notches = Math.trunc(turned / 120);
            if (notches) { root.offset -= notches; turned -= notches * 120; }
        }
    }
    Column {
        id: monthCol
        anchors { left: day.right; leftMargin: Theme.s(14); right: parent.right }
        spacing: Theme.s(4)
        Item {
            width: parent.width; height: Theme.s(30)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                x: Theme.s(6)
                spacing: Theme.s(5)
                Label { text: Qt.formatDateTime(root.month, "MMMM"); color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
                Label { text: Qt.formatDateTime(root.month, "yyyy"); color: Theme.textDim; font.pixelSize: Theme.s(15) }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                BarButton { visible: root.offset !== 0 || root.selected !== ""; implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); tooltip: "Today"
                    Icon { text: "today"; size: Theme.s(16) } onClicked: root.reset() }
                BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); tooltip: "Previous month"; Icon { text: "chevron_left"; size: Theme.s(18) } onClicked: root.offset-- }
                BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); tooltip: "Next month"; Icon { text: "chevron_right"; size: Theme.s(18) } onClicked: root.offset++ }
                BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); tooltip: "Open calendar"
                    Icon { text: "open_in_new"; size: Theme.s(15) } onClicked: root.openWindow(root.selectedKey) }
            }
        }
        Grid {
            id: grid
            columns: 7
            width: parent.width
            readonly property int cellW: width / 7
            Repeater {
                model: ["M", "T", "W", "T", "F", "S", "S"]
                Label { required property string modelData; width: grid.cellW; height: Theme.s(20); horizontalAlignment: Text.AlignHCenter; text: modelData; color: Theme.textDim; font.pixelSize: Theme.s(11) }
            }
            Repeater {
                model: root.cells
                delegate: Item {
                    id: cell
                    required property date modelData
                    readonly property string key: Qt.formatDateTime(modelData, "yyyy-MM-dd")
                    readonly property bool today: key === root.todayKey
                    readonly property bool other: modelData.getMonth() !== root.month.getMonth()
                    readonly property bool special: CalendarEvents.eventsOn(key).some(ev => !CalendarEvents.isRoutine(ev))
                    width: grid.cellW; height: Theme.s(29)
                    Rectangle {
                        anchors.centerIn: parent
                        width: Theme.s(27); height: width; radius: width / 2
                        color: cell.today ? Theme.primary : dayMouse.containsMouse ? Theme.layer3 : "transparent"
                        border.width: cell.key === root.selectedKey && !cell.today ? Theme.s(1.5) : 0
                        border.color: Theme.textHi
                    }
                    Label {
                        anchors.centerIn: parent
                        text: cell.modelData.getDate()
                        font.pixelSize: Theme.s(12)
                        font.weight: cell.today || cell.special ? Font.Bold : Font.Normal
                        color: cell.today ? Theme.textOnPrimary : Holidays.on(cell.key).length ? Theme.error : cell.special ? Theme.textHi : Theme.text
                        opacity: cell.other && !cell.today ? 0.4 : 1
                    }
                    MouseArea {
                        id: dayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selected = cell.today ? "" : cell.key
                        onDoubleClicked: root.openWindow(cell.key)
                    }
                }
            }
        }
    }
}
