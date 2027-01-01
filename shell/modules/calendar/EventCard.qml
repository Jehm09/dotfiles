pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Event in the side panel: time, title and calendar in a row; a click expands the details
// (location, description, join the meeting, open in Evolution).
Rectangle {
    id: root
    property var ev
    property bool expanded: false
    signal toggled
    readonly property var calendar: CalendarEvents.calendarOf(ev)
    readonly property bool isPast: CalendarEvents.endOf(ev) < new Date()

    property string day: ""            // in a list of several days: shown over the time

    width: parent?.width ?? 0
    implicitHeight: col.implicitHeight + Theme.s(16)
    radius: Theme.radiusControl
    color: expanded || area.containsMouse ? Theme.layer2 : "transparent"
    opacity: isPast && !expanded ? 0.6 : 1

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggled() }
    readonly property string hour: {
        if (!ev.allDay) return Qt.formatTime(CalendarEvents.startOf(ev), "hh:mm");
        return "All day";
    }
    Column {
        id: when
        x: Theme.s(8); y: Theme.s(8)
        width: Theme.s(root.day ? 76 : 50)
        Label { visible: root.day !== ""; width: parent.width; text: root.day; color: Theme.text; font.pixelSize: Theme.s(12) }
        Label { width: parent.width; text: root.hour; color: Theme.textDim; font.pixelSize: Theme.s(12) }
    }
    Rectangle { anchors { left: when.right; leftMargin: Theme.s(4) } y: Theme.s(9); width: Theme.s(3); height: parent.height - y * 2; radius: width / 2; color: CalendarEvents.colorOf(root.ev) }

    Column {
        id: col
        anchors { left: when.right; leftMargin: Theme.s(17); right: parent.right; rightMargin: Theme.s(8) }
        y: Theme.s(8)
        spacing: Theme.s(2)
        Label { width: parent.width; wrapMode: root.expanded ? Text.WordWrap : Text.NoWrap; elide: root.expanded ? Text.ElideNone : Text.ElideRight; text: CalendarEvents.titleOf(root.ev); color: Theme.textHi; font.weight: Font.Medium }
        Label {
            width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(12)
            text: {
                const name = root.calendar.name.split("@")[0];      // the main one is called like the account
                if (!root.ev.allDay) return `until ${Qt.formatTime(CalendarEvents.endOf(root.ev), "hh:mm")} · ${name}`;
                // Several days: "20 Dec – 22 Dec"
                const start = CalendarEvents.startOf(root.ev), last = new Date(CalendarEvents.endOf(root.ev).getTime() - 86400000);
                return last <= start ? name : `${Qt.formatDateTime(start, "d MMM")} – ${Qt.formatDateTime(last, "d MMM")} · ${name}`;
            }
        }
        Label { visible: root.expanded && root.calendar.name !== root.calendar.account; width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(11); text: root.calendar.account }

        // Details
        Column {
            visible: root.expanded
            width: parent.width
            topPadding: Theme.s(8)
            spacing: Theme.s(8)
            Row {
                visible: (root.ev.location ?? "") !== ""
                width: parent.width; spacing: Theme.s(6)
                Icon { id: pin; text: "location_on"; size: Theme.s(16); color: Theme.textDim }
                Label { width: parent.width - pin.width - Theme.s(6); wrapMode: Text.WordWrap; elide: Text.ElideNone; text: root.ev.location ?? ""; font.pixelSize: Theme.s(12) }
            }
            TextEdit {
                visible: (root.ev.description ?? "") !== ""
                width: parent.width
                readOnly: true; selectByMouse: true
                wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
                text: root.ev.description ?? ""
                color: Theme.textDim; selectionColor: Theme.primaryContainer
                font.family: Theme.font; font.pixelSize: Theme.s(12)
            }
            Row {
                spacing: Theme.s(6)
                BarButton {
                    visible: (root.ev.meetingUrl ?? "") !== ""
                    implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.primaryContainer
                    Icon { text: "videocam"; size: Theme.s(16); color: Theme.textOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Join meeting"; font.pixelSize: Theme.s(12); color: Theme.textOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                    onClicked: Qt.openUrlExternally(root.ev.meetingUrl)
                }
                BarButton {
                    implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer4
                    Icon { text: "open_in_new"; size: Theme.s(15); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Open in Evolution"; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                    onClicked: Quickshell.execDetached(["evolution", "-c", "calendar"])
                }
            }
        }
    }
}
