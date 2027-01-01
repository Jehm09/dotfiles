pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// A day in the month grid: number (today highlighted, holidays in red), its forecast and what is out of the routine. What repeats
// every day is only counted at the bottom: listed, it filled every cell and hid the rest.
Item {
    id: root
    property date date
    property bool inMonth: true
    property bool isToday: false
    property bool isSelected: false
    property bool weekend: false
    property bool first: false        // first column: no line on its left
    signal picked
    signal eventPicked(string uid)

    readonly property string iso: Qt.formatDateTime(date, "yyyy-MM-dd")
    property bool filled: true        // false: still without its events (the window is opening)
    readonly property var all: filled ? CalendarEvents.eventsOn(iso) : []
    readonly property var events: all.filter(ev => !CalendarEvents.isRoutine(ev))
    readonly property int routine: all.length - events.length
    readonly property var holidays: Holidays.on(iso)
    readonly property var forecast: Weather.daily.find(d => Qt.formatDateTime(d.date, "yyyy-MM-dd") === iso) ?? null
    readonly property real chipH: Theme.s(22)
    readonly property int capacity: Math.max(0, Math.floor((height - Theme.s(routine ? 54 : 38)) / (chipH + Theme.s(3))))
    readonly property int shown: events.length > capacity ? Math.max(0, capacity - 1) : events.length

    Rectangle { anchors.fill: parent; color: area.containsMouse ? Theme.layer2 : root.weekend ? Theme.layer1 : "transparent" }
    Rectangle { width: parent.width; height: 1; color: Theme.line }
    Rectangle { visible: !root.first; width: 1; height: parent.height; color: Theme.line }
    Rectangle { visible: root.isSelected; anchors { fill: parent; margins: Theme.s(2) } radius: Theme.radiusControl; color: "transparent"; border.width: Theme.s(1.5); border.color: Theme.primary }

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.picked() }

    Column {
        id: body
        anchors { fill: parent; margins: Theme.s(7) }
        spacing: Theme.s(3)
        opacity: root.inMonth || root.isToday ? 1 : 0.4
        Item {
            width: parent.width; height: Theme.s(25)
            Rectangle {
                id: badge
                width: Theme.s(25); height: width; radius: width / 2
                color: root.isToday ? Theme.primary : "transparent"
                Label { anchors.centerIn: parent; text: root.date.getDate(); font.pixelSize: Theme.s(13)
                    font.weight: root.isToday || root.events.length ? Font.DemiBold : Font.Normal
                    color: root.isToday ? Theme.textOnPrimary : root.holidays.length ? Theme.error : root.events.length ? Theme.textHi : Theme.text }
            }
            Row {
                id: sky
                visible: !!root.forecast && root.width > Theme.s(90)
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(3)
                WeatherIcon { name: root.forecast?.icon ?? "cloud"; size: Theme.s(15); anchors.verticalCenter: parent.verticalCenter }
                Label { text: (root.forecast?.max ?? 0) + "°"; color: Theme.textDim; font.pixelSize: Theme.s(11); anchors.verticalCenter: parent.verticalCenter }
            }
            Label {
                anchors { left: badge.right; leftMargin: Theme.s(4); right: sky.visible ? sky.left : parent.right; rightMargin: sky.visible ? Theme.s(4) : 0; verticalCenter: parent.verticalCenter }
                visible: root.holidays.length > 0
                text: root.holidays[0] ?? ""; color: Theme.error; font.pixelSize: Theme.s(11)
            }
        }
        Repeater {
            model: root.events.slice(0, root.shown)
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property color evColor: CalendarEvents.colorOf(modelData)
                width: body.width; height: root.chipH
                radius: Theme.radiusSmall
                color: Qt.rgba(evColor.r, evColor.g, evColor.b, chipArea.containsMouse ? 0.34 : 0.2)
                Rectangle { x: Theme.s(3); anchors.verticalCenter: parent.verticalCenter; width: Theme.s(3); height: parent.height - Theme.s(8); radius: width / 2; color: chip.evColor }
                Label {
                    id: chipTime
                    visible: !chip.modelData.allDay
                    width: visible ? implicitWidth : 0
                    anchors { left: parent.left; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    text: Qt.formatTime(CalendarEvents.startOf(chip.modelData), "hh:mm"); font.pixelSize: Theme.s(11); color: Theme.textDim
                }
                Label {
                    anchors { left: chipTime.right; leftMargin: chipTime.visible ? Theme.s(5) : 0; right: parent.right; rightMargin: Theme.s(5); verticalCenter: parent.verticalCenter }
                    text: CalendarEvents.titleOf(chip.modelData); font.pixelSize: Theme.s(11.5); color: Theme.textHi
                }
                MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.eventPicked(chip.modelData.uid) }
            }
        }
        Label {
            visible: root.events.length > root.shown
            leftPadding: Theme.s(4)
            text: `+${root.events.length - root.shown} more`; font.pixelSize: Theme.s(11); color: Theme.textDim
        }
    }
    Label {
        visible: root.routine > 0
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: Theme.s(11); bottomMargin: Theme.s(6) }
        opacity: root.inMonth ? 0.8 : 0.35
        text: `${root.routine} routine`; color: Theme.textDim; font.pixelSize: Theme.s(11)
    }
}
