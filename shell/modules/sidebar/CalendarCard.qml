pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Calendario del mes (siempre 6 filas, para que no cambie de tamaño al navegar) con puntos por los
// eventos de cada día (color de su calendario) y festivos en rojo. Abajo, la agenda del día elegido.
// Doble clic en un día (o el botón de arriba) abre la ventana de calendario completa.
Rectangle {
    id: root
    radius: Theme.radiusCard
    color: Theme.layer2
    border.width: 1
    border.color: Theme.line
    implicitHeight: col.implicitHeight + Theme.s(16)

    SystemClock { id: clock; precision: SystemClock.Hours }
    readonly property string todayKey: Qt.formatDate(clock.date, "yyyy-MM-dd")
    property int offset: 0                    // meses desde el actual
    readonly property date month: new Date(clock.date.getFullYear(), clock.date.getMonth() + offset, 1)
    property string selected: ""              // "" = hoy
    readonly property string selectedKey: selected || todayKey

    function reset() { offset = 0; selected = ""; }
    onMonthChanged: { Holidays.ensureYear(month.getFullYear()); Holidays.ensureYear(month.getFullYear() + 1); }

    // 42 días desde el lunes de la semana del 1
    readonly property var cells: {
        const first = new Date(month), startDow = (first.getDay() + 6) % 7, out = [];
        for (let i = 0; i < 42; i++) out.push(new Date(first.getFullYear(), first.getMonth(), 1 - startDow + i));
        return out;
    }

    // Agenda del día elegido: festivos primero, luego eventos
    readonly property var agenda: [
        ...Holidays.on(selectedKey).map(name => ({ holiday: true, title: name, time: "Holiday", color: Theme.error })),
        ...CalendarEvents.eventsOn(selectedKey).map(ev => ({ holiday: false, title: CalendarEvents.titleOf(ev), time: CalendarEvents.timeLabel(ev),
            color: CalendarEvents.colorOf(ev), location: ev.location ?? "", meetingUrl: ev.meetingUrl ?? "" }))
    ]

    Column {
        id: col
        x: Theme.s(10); y: Theme.s(8)
        width: parent.width - Theme.s(20)
        spacing: Theme.s(4)

        Item {
            width: parent.width; height: Theme.s(30)
            Label { anchors.verticalCenter: parent.verticalCenter; color: Theme.textHi; font.weight: Font.Medium
                text: Qt.formatDate(root.month, "MMMM yyyy") }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                BarButton { visible: root.offset !== 0 || root.selected !== ""; implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); tooltip: "Today"
                    Icon { text: "today"; size: Theme.s(16) } onClicked: root.reset() }
                BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); Icon { text: "chevron_left"; size: Theme.s(18) } onClicked: root.offset-- }
                BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); Icon { text: "chevron_right"; size: Theme.s(18) } onClicked: root.offset++ }
                BarButton { implicitWidth: Theme.s(26); implicitHeight: Theme.s(26); tooltip: "Open calendar"
                    Icon { text: "open_in_new"; size: Theme.s(15) } onClicked: { CalendarEvents.openWindow(root.selectedKey); GlobalState.sidebarOpen = false; } }
            }
        }

        Grid {
            id: grid
            columns: 7
            width: parent.width
            readonly property real cw: width / 7
            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                Label { required property string modelData; width: grid.cw; height: Theme.s(20); horizontalAlignment: Text.AlignHCenter; text: modelData; color: Theme.outline; font.pixelSize: Theme.s(11) }
            }
            Repeater {
                model: root.cells
                delegate: Item {
                    id: cell
                    required property var modelData
                    readonly property string key: Qt.formatDate(modelData, "yyyy-MM-dd")
                    readonly property bool today: key === root.todayKey
                    readonly property bool picked: key === root.selectedKey && !today
                    readonly property bool other: modelData.getMonth() !== root.month.getMonth()
                    readonly property var holidays: Holidays.on(key)
                    readonly property var events: CalendarEvents.eventsOn(key)
                    width: grid.cw; height: Theme.s(32)

                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - Theme.s(4), Theme.s(40)); height: parent.height - Theme.s(2)
                        radius: Theme.s(7)
                        color: cell.today ? Theme.primary : cell.picked ? Theme.layer4 : hh.hovered ? Theme.layer3 : "transparent"
                        border.width: cell.picked ? 1 : 0
                        border.color: Theme.primary
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Theme.s(5)
                        text: cell.modelData.getDate()
                        font.pixelSize: Theme.s(12)
                        font.weight: cell.today ? Font.DemiBold : Font.Normal
                        color: cell.today ? Theme.onPrimary : cell.holidays.length ? Theme.error : cell.other ? Theme.outline : Theme.text
                        opacity: cell.other && !cell.today ? 0.6 : 1
                    }
                    // Un punto por evento (máx. 3), del color de su calendario
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.s(4) }
                        spacing: Theme.s(2)
                        Repeater {
                            model: cell.events.slice(0, 3)
                            Rectangle {
                                required property var modelData
                                width: Theme.s(4); height: width; radius: width / 2
                                color: cell.today ? Theme.onPrimary : CalendarEvents.colorOf(modelData)
                                opacity: cell.other ? 0.6 : 1
                            }
                        }
                    }
                    HoverHandler { id: hh }
                    TapHandler { onTapped: root.selected = cell.key === root.todayKey ? "" : cell.key; onDoubleTapped: { CalendarEvents.openWindow(cell.key); GlobalState.sidebarOpen = false; } }
                    onHoveredChanged: {
                        if (hovered && (holidays.length > 0 || events.length > 0)) root.tipCell = cell;
                        else if (root.tipCell === cell) root.tipCell = null;
                    }
                    readonly property bool hovered: hh.hovered
                }
            }
        }

        // ---------- agenda del día ----------
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Item {
            width: parent.width; height: Theme.s(22)
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: (root.selectedKey === root.todayKey ? "Today · " : "") + Qt.formatDate(new Date(root.selectedKey + "T00:00"), "dddd d MMMM")
                color: Theme.textDim; font.pixelSize: Theme.s(11.5); font.weight: Font.Medium
            }
            Label {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: CalendarEvents.syncing
                text: "Syncing…"; color: Theme.outline; font.pixelSize: Theme.s(11)
            }
        }
        ListView {
            id: agendaList
            width: parent.width
            // Alto fijo: el sidebar no salta según cuántos eventos tenga el día
            height: Theme.s(96)
            clip: true
            spacing: Theme.s(4)
            boundsBehavior: Flickable.StopAtBounds
            model: root.agenda
            delegate: Rectangle {
                id: item
                required property var modelData
                width: agendaList.width; height: Theme.s(28)
                radius: Theme.radiusSmall
                color: ih.hovered && item.modelData.meetingUrl ? Theme.layer3 : "transparent"
                Rectangle { x: Theme.s(2); anchors.verticalCenter: parent.verticalCenter; width: Theme.s(3); height: parent.height - Theme.s(8); radius: width / 2; color: item.modelData.color }
                Label {
                    id: time
                    x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter
                    width: Theme.s(84)
                    text: item.modelData.time; color: Theme.textDim; font.pixelSize: Theme.s(11)
                }
                Label {
                    anchors { left: time.right; right: item.modelData.meetingUrl ? join.left : parent.right; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
                    text: item.modelData.title + (item.modelData.location ? `  ·  ${item.modelData.location}` : "")
                    color: Theme.text; font.pixelSize: Theme.s(12); elide: Text.ElideRight
                }
                Icon {
                    id: join
                    anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                    visible: !!item.modelData.meetingUrl
                    text: "videocam"; size: Theme.s(16); color: Theme.primary
                }
                HoverHandler { id: ih; cursorShape: item.modelData.meetingUrl ? Qt.PointingHandCursor : Qt.ArrowCursor }
                TapHandler { enabled: !!item.modelData.meetingUrl; onTapped: { Qt.openUrlExternally(item.modelData.meetingUrl); GlobalState.sidebarOpen = false; } }
            }
            Label {
                anchors.centerIn: parent
                visible: root.agenda.length === 0
                text: CalendarEvents.accounts.length ? "Nothing scheduled" : "No calendars — add an account in Evolution"
                color: Theme.outline; font.pixelSize: Theme.s(12)
            }
        }
    }
    // Tooltip del día bajo el mouse, dentro de la tarjeta (el sidebar está pegado al borde de la pantalla)
    property Item tipCell: null
    Rectangle {
        id: tip
        readonly property var cell: root.tipCell
        visible: cell !== null
        z: 10
        width: Math.min(tipText.implicitWidth + Theme.s(16), root.width - Theme.s(16))
        height: tipText.implicitHeight + Theme.s(10)
        radius: Theme.radiusSmall
        color: Theme.layer4
        border.width: 1; border.color: Theme.line
        readonly property point at: cell ? cell.mapToItem(root, cell.width / 2, 0) : Qt.point(0, 0)
        x: Math.max(Theme.s(8), Math.min(root.width - width - Theme.s(8), at.x - width / 2))
        y: Math.max(Theme.s(4), at.y - height - Theme.s(2))
        Text {
            id: tipText
            x: Theme.s(8); y: Theme.s(5)
            width: Math.min(implicitWidth, root.width - Theme.s(32))
            text: tip.cell ? [...tip.cell.holidays, ...tip.cell.events.map(ev => (ev.allDay ? "" : Qt.formatTime(CalendarEvents.startOf(ev), "hh:mm") + "  ") + CalendarEvents.titleOf(ev))].slice(0, 6).join("\n") : ""
            color: Theme.textHi; font.family: Theme.font; font.pixelSize: Theme.s(11)
            elide: Text.ElideRight
        }
    }
    WheelHandler { target: null; onWheel: ev => { if (!agendaList.contains(agendaList.mapFromItem(root, ev.x, ev.y))) root.offset += ev.angleDelta.y > 0 ? -1 : 1; } }
}
