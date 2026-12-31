pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// A day in the month grid: number (today highlighted, holidays in red) and the events that fit.
// All-day = color bar; timed = dot, time and title.
Rectangle {
    id: root
    property date date
    property bool inMonth: true
    property bool isToday: false
    property bool isSelected: false
    signal picked
    signal eventPicked(string uid)

    readonly property string iso: Qt.formatDate(date, "yyyy-MM-dd")
    property bool filled: true        // false: still without its events (the window is opening)
    readonly property var events: filled ? CalendarEvents.eventsOn(iso) : []
    readonly property var holidays: Holidays.on(iso)
    readonly property real chipH: Theme.s(19)
    readonly property int capacity: Math.max(0, Math.floor((height - Theme.s(34)) / (chipH + Theme.s(2))))
    readonly property int shown: events.length > capacity ? Math.max(0, capacity - 1) : events.length

    radius: Theme.radiusControl
    color: area.containsMouse ? Theme.layer3 : Theme.layer2
    border.width: isSelected ? 2 : 0
    border.color: Theme.primary
    opacity: inMonth ? 1 : 0.5

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: root.picked() }

    Column {
        id: body
        anchors { fill: parent; margins: Theme.s(5) }
        spacing: Theme.s(2)
        Item {
            width: parent.width; height: Theme.s(24)
            Rectangle {
                width: Math.max(Theme.s(24), num.implicitWidth + Theme.s(10)); height: Theme.s(24); radius: height / 2
                color: root.isToday ? Theme.primary : "transparent"
                Label { id: num; anchors.centerIn: parent; text: root.date.getDate(); font.pixelSize: Theme.s(12.5)
                    font.weight: root.isToday || root.holidays.length ? Font.DemiBold : Font.Normal
                    color: root.isToday ? Theme.textOnPrimary : root.holidays.length ? Theme.error : Theme.text }
            }
            Label {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, parent.width - Theme.s(32))
                visible: root.holidays.length > 0 && root.width > Theme.s(110)
                text: root.holidays[0] ?? ""; color: Theme.error; font.pixelSize: Theme.s(10.5)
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
                color: modelData.allDay ? Qt.rgba(evColor.r, evColor.g, evColor.b, 0.3) : chipArea.containsMouse ? Theme.layer4 : "transparent"
                Row {
                    anchors { left: parent.left; leftMargin: Theme.s(4); right: parent.right; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
                    spacing: Theme.s(4)
                    Rectangle { visible: !chip.modelData.allDay; width: Theme.s(7); height: width; radius: width / 2; color: chip.evColor; anchors.verticalCenter: parent.verticalCenter }
                    Label { visible: !chip.modelData.allDay; text: Qt.formatTime(CalendarEvents.startOf(chip.modelData), "hh:mm"); font.pixelSize: Theme.s(10.5); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    Label { width: parent.width - x; text: CalendarEvents.titleOf(chip.modelData); font.pixelSize: Theme.s(10.5); anchors.verticalCenter: parent.verticalCenter
                        color: Theme.text; font.weight: chip.modelData.allDay ? Font.Medium : Font.Normal }
                }
                MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.eventPicked(chip.modelData.uid) }
            }
        }
        Label {
            visible: root.events.length > root.shown
            leftPadding: Theme.s(4)
            text: `+${root.events.length - root.shown} more`; font.pixelSize: Theme.s(10.5); color: Theme.textDim
        }
    }
}
