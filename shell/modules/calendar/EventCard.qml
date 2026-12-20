pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Evento en el panel lateral: título, hora y calendario; con un clic se despliega el detalle
// (lugar, descripción, unirse a la reunión, abrir en Evolution).
Rectangle {
    id: root
    property var ev
    property bool expanded: false
    signal toggled
    readonly property var calendar: CalendarEvents.calendarOf(ev)
    readonly property bool isPast: CalendarEvents.endOf(ev) < new Date()

    width: parent?.width ?? 0
    implicitHeight: col.implicitHeight + Theme.s(20)
    radius: Theme.radiusControl
    color: area.containsMouse && !expanded ? Theme.layer3 : Theme.layer2
    border.width: expanded ? 1 : 0
    border.color: Theme.line
    opacity: isPast ? 0.6 : 1

    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.toggled() }
    Rectangle { x: Theme.s(8); y: Theme.s(10); width: Theme.s(4); height: parent.height - Theme.s(20); radius: width / 2; color: CalendarEvents.colorOf(root.ev) }

    Column {
        id: col
        x: Theme.s(22); y: Theme.s(10)
        width: parent.width - Theme.s(34)
        spacing: Theme.s(3)
        Label { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; text: CalendarEvents.titleOf(root.ev); color: Theme.textHi; font.weight: Font.Medium }
        Label {
            width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(12)
            text: {
                if (!root.ev.allDay) return CalendarEvents.timeLabel(root.ev);
                // Varios días: "20 Dec – 22 Dec"
                const start = CalendarEvents.startOf(root.ev), last = new Date(CalendarEvents.endOf(root.ev).getTime() - 86400000);
                return last <= start ? "All day" : `${Qt.formatDate(start, "d MMM")} – ${Qt.formatDate(last, "d MMM")}`;
            }
        }
        Label { width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(11)
            text: root.calendar.name === root.calendar.account ? root.calendar.name : `${root.calendar.name} · ${root.calendar.account}` }

        // Detalle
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
