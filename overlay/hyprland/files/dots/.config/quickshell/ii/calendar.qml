//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma Env QT_SCALE_FACTOR=1

// Calendario de solo lectura con los eventos de las cuentas de Settings → Calendar.
// Se abre con QsLaunch.openCalendar(día) (sidebar, popup del reloj, avisos); una sola instancia.

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import "modules/ii/sidebarRight/calendar/calendar_layout.js" as CalendarLayout

ApplicationWindow {
    id: root
    title: "illogical-impulse Calendar"
    visible: true
    onClosing: Qt.quit()
    minimumWidth: 820
    minimumHeight: 560
    width: 1200
    height: 780
    color: Appearance.m3colors.m3background

    readonly property var calLocale: Qt.locale(Config.options.calendar.locale)
    // "Hoy" con la fecha del reloj y cada vez que la ventana se activa (tras suspender, el reloj solo no alcanzaba).
    property int activations: 0
    onActiveChanged: if (active) activations++
    readonly property date today: {
        const refresh = [DateTime.date, root.activations];
        const now = new Date();
        return new Date(now.getFullYear(), now.getMonth(), now.getDate());
    }
    property date selectedDate: root.today
    readonly property string selectedIso: CalendarEvents.isoDate(root.selectedDate)
    // Mes visible = el de la fecha elegida.
    readonly property date viewMonth: new Date(root.selectedDate.getFullYear(), root.selectedDate.getMonth(), 1)
    readonly property bool viewingCurrentMonth: root.viewMonth.getFullYear() === root.today.getFullYear() && root.viewMonth.getMonth() === root.today.getMonth()
    readonly property var grid: CalendarLayout.getCalendarLayout(root.viewingCurrentMonth ? root.today : root.viewMonth, root.viewingCurrentMonth)
    property string panelMode: Quickshell.env("QS_CALENDAR_PANEL") || "day" // day | upcoming
    property string expandedUid: ""

    onViewMonthChanged: Holidays.ensureYear(root.viewMonth.getFullYear())

    function select(date) {
        root.selectedDate = new Date(date.getFullYear(), date.getMonth(), date.getDate());
        root.panelMode = "day";
    }
    function selectIso(iso) {
        const [y, m, d] = iso.split("-").map(Number);
        if (y && m && d) root.select(new Date(y, m - 1, d));
    }
    function shiftDays(n) {
        root.select(new Date(root.selectedDate.getFullYear(), root.selectedDate.getMonth(), root.selectedDate.getDate() + n));
    }
    function shiftMonths(n) {
        const target = new Date(root.selectedDate.getFullYear(), root.selectedDate.getMonth() + n, 1);
        const lastDay = new Date(target.getFullYear(), target.getMonth() + 1, 0).getDate();
        root.select(new Date(target.getFullYear(), target.getMonth(), Math.min(root.selectedDate.getDate(), lastDay)));
    }

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme();
        const startDay = Quickshell.env("QS_CALENDAR_DATE");
        if (startDay) root.selectIso(startDay);
        Holidays.ensureYear(root.viewMonth.getFullYear());
    }

    IpcHandler {
        target: "calendarApp"
        function show(day: string): void {
            root.selectIso(day);
        }
    }

    // Atajos de ventana (no Keys): los botones se quedan con el foco al hacer clic.
    Shortcut { sequence: "Left"; onActivated: root.shiftDays(-1) }
    Shortcut { sequence: "Right"; onActivated: root.shiftDays(1) }
    Shortcut { sequence: "Up"; onActivated: root.shiftDays(-7) }
    Shortcut { sequence: "Down"; onActivated: root.shiftDays(7) }
    Shortcut { sequence: "PgUp"; onActivated: root.shiftMonths(-1) }
    Shortcut { sequence: "PgDown"; onActivated: root.shiftMonths(1) }
    Shortcut { sequences: ["T", "Home"]; onActivated: root.select(root.today) }
    Shortcut { sequence: "Escape"; onActivated: root.close() }

    ColumnLayout {
        anchors {
            fill: parent
            margins: 12
        }
        spacing: 10

        // --- Encabezado -----------------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            HeaderButton {
                symbol: "today"
                label: Translation.tr("Today")
                onClicked: root.select(root.today)
            }
            HeaderButton {
                symbol: "chevron_left"
                onClicked: root.shiftMonths(-1)
            }
            HeaderButton {
                symbol: "chevron_right"
                onClicked: root.shiftMonths(1)
            }
            StyledText {
                Layout.leftMargin: 8
                text: {
                    const label = root.viewMonth.toLocaleDateString(root.calLocale, "MMMM yyyy");
                    return label.charAt(0).toUpperCase() + label.slice(1);
                }
                font.family: Appearance.font.family.title
                font.pixelSize: Appearance.font.pixelSize.title + 4
                font.variableAxes: Appearance.font.variableAxes.title
                color: Appearance.m3colors.m3onBackground
            }
            Item { Layout.fillWidth: true }
            StyledText {
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
                text: {
                    DateTime.time;
                    if (CalendarEvents.syncing) return Translation.tr("Syncing...");
                    if (CalendarEvents.accounts.length === 0) return Translation.tr("No accounts connected");
                    if (!CalendarEvents.syncedAt) return "";
                    const minutes = Math.floor((Date.now() - CalendarEvents.syncedAt) / 60000);
                    return minutes < 1 ? Translation.tr("Synced just now") : Translation.tr("Synced %1 min ago").arg(minutes);
                }
            }
            HeaderButton {
                visible: CalendarEvents.accounts.length > 0
                enabled: !CalendarEvents.syncing
                symbol: "sync"
                spinning: CalendarEvents.syncing
                tooltip: Translation.tr("Sync now")
                onClicked: CalendarEvents.sync(true)
            }
            HeaderButton {
                symbol: "settings"
                tooltip: Translation.tr("Accounts and colors")
                onClicked: QsLaunch.openSettings("CalendarConfig")
            }
            HeaderButton {
                symbol: "close"
                onClicked: root.close()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // --- Mes ------------------------------------------------------------------------------
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Appearance.rounding.normal
                color: Appearance.m3colors.m3surfaceContainerLow

                ColumnLayout {
                    anchors {
                        fill: parent
                        margins: 8
                    }
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: 7
                            delegate: StyledText {
                                required property int index
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                horizontalAlignment: Text.AlignHCenter
                                // 5 ene 2026 fue lunes: de ahí salen los nombres en el idioma del calendario.
                                text: new Date(2026, 0, 5 + index).toLocaleDateString(root.calLocale, "ddd")
                                color: Appearance.colors.colSubtext
                                font.pixelSize: Appearance.font.pixelSize.small
                                font.weight: Font.Medium
                            }
                        }
                    }

                    Item {
                        id: monthArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        readonly property real cellWidth: (width - 6 * 4) / 7
                        readonly property real cellHeight: (height - 5 * 4) / 6

                        WheelHandler {
                            onWheel: event => root.shiftMonths(event.angleDelta.y > 0 ? -1 : 1)
                        }

                        Grid {
                            columns: 7
                            spacing: 4
                            Repeater {
                                model: 42
                                delegate: DayCell {
                                    required property int index
                                    info: root.grid[Math.floor(index / 7)][index % 7]
                                    width: monthArea.cellWidth
                                    height: monthArea.cellHeight
                                }
                            }
                        }
                    }
                }
            }

            // --- Panel lateral -------------------------------------------------------------------
            Rectangle {
                Layout.preferredWidth: Math.min(400, Math.max(320, root.width * 0.3))
                Layout.fillHeight: true
                radius: Appearance.rounding.normal
                color: Appearance.m3colors.m3surfaceContainerLow

                ColumnLayout {
                    anchors {
                        fill: parent
                        margins: 12
                    }
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "day", label: Translation.tr("Day"), icon: "calendar_view_day" },
                                { id: "upcoming", label: Translation.tr("Upcoming"), icon: "event_upcoming" }
                            ]
                            delegate: RippleButtonWithIcon {
                                required property var modelData
                                Layout.fillWidth: true
                                toggled: root.panelMode === modelData.id
                                materialIcon: modelData.icon
                                mainText: modelData.label
                                colBackground: Appearance.m3colors.m3surfaceContainerHigh
                                colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                onClicked: root.panelMode = modelData.id
                            }
                        }
                    }

                    StyledFlickable {
                        id: agendaFlickable
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: width
                        contentHeight: agendaColumn.implicitHeight

                        ColumnLayout {
                            id: agendaColumn
                            width: agendaFlickable.width
                            spacing: 6

                            Loader {
                                Layout.fillWidth: true
                                sourceComponent: root.panelMode === "day" ? dayAgenda : upcomingAgenda
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Agenda del día elegido ----------------------------------------------------------------------
    Component {
        id: dayAgenda
        ColumnLayout {
            id: dayColumn
            spacing: 6
            readonly property var holidays: Holidays.holidaysOn(root.selectedIso)
            readonly property var events: CalendarEvents.eventsOn(root.selectedIso)

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: {
                    const label = root.selectedDate.toLocaleDateString(root.calLocale, "dddd d MMMM yyyy");
                    return label.charAt(0).toUpperCase() + label.slice(1);
                }
                font.pixelSize: Appearance.font.pixelSize.larger
                font.weight: Font.Medium
                color: Appearance.m3colors.m3onSurface
            }
            Repeater {
                model: dayColumn.holidays
                delegate: RowLayout {
                    id: holidayRow
                    required property var modelData
                    spacing: 8
                    MaterialSymbol {
                        text: "celebration"
                        iconSize: Appearance.font.pixelSize.larger
                        color: "#ff5449"
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: Holidays.displayName(holidayRow.modelData)
                        color: "#ff5449"
                    }
                }
            }
            // Primera sincronización todavía sin eventos: el indicador que cambia de forma en vez de "No events".
            MaterialLoadingIndicator {
                visible: CalendarEvents.syncing && CalendarEvents.events.length === 0
                Layout.topMargin: 20
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 48
            }
            StyledText {
                visible: dayColumn.events.length === 0 && !(CalendarEvents.syncing && CalendarEvents.events.length === 0)
                Layout.topMargin: 20
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                color: Appearance.colors.colSubtext
                text: CalendarEvents.accounts.length === 0 ? Translation.tr("Add your accounts in Evolution") : Translation.tr("No events")
            }
            Repeater {
                model: dayColumn.events
                delegate: EventCard {}
            }
        }
    }

    // --- Próximos 30 días, agrupados por día ---------------------------------------------------------
    Component {
        id: upcomingAgenda
        ColumnLayout {
            id: upcomingColumn
            spacing: 6
            readonly property var groups: {
                DateTime.time;
                const byDay = {};
                const groupFor = date => {
                    const iso = CalendarEvents.isoDate(date);
                    return byDay[iso] = byDay[iso] ?? { iso: iso, date: date, holidays: [], events: [] };
                };
                for (const ev of CalendarEvents.upcoming(200, 30)) {
                    const start = CalendarEvents.startOf(ev);
                    groupFor(start < root.today ? root.today : start).events.push(ev);
                }
                // Festivos de la API (Settings → Calendar → Holidays), no los de Google: esos marcan fechas que no son feriado.
                for (let i = 0; i < 30; i++) {
                    const date = new Date(root.today.getFullYear(), root.today.getMonth(), root.today.getDate() + i);
                    const holidays = Holidays.holidaysOn(CalendarEvents.isoDate(date));
                    if (holidays.length > 0) groupFor(date).holidays = holidays;
                }
                return Object.values(byDay).sort((a, b) => a.iso.localeCompare(b.iso));
            }
            StyledText {
                visible: upcomingColumn.groups.length === 0
                Layout.topMargin: 20
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                color: Appearance.colors.colSubtext
                text: Translation.tr("Nothing in the next 30 days")
            }
            Repeater {
                model: upcomingColumn.groups
                delegate: ColumnLayout {
                    id: group
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    StyledText {
                        Layout.topMargin: 6
                        text: {
                            const label = CalendarEvents.dayLabel(group.modelData.date);
                            const date = group.modelData.date.toLocaleDateString(root.calLocale, "dddd d MMMM");
                            const relative = label === Translation.tr("Today") || label === Translation.tr("Tomorrow");
                            return relative ? `${label} · ${date}` : date.charAt(0).toUpperCase() + date.slice(1);
                        }
                        font.weight: Font.Medium
                        color: Appearance.colors.colPrimary
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectIso(group.modelData.iso)
                        }
                    }
                    Repeater {
                        model: group.modelData.holidays
                        delegate: RowLayout {
                            id: upcomingHoliday
                            required property var modelData
                            spacing: 8
                            MaterialSymbol {
                                text: "celebration"
                                iconSize: Appearance.font.pixelSize.larger
                                color: "#ff5449"
                            }
                            StyledText {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: Holidays.displayName(upcomingHoliday.modelData)
                                color: "#ff5449"
                            }
                        }
                    }
                    Repeater {
                        model: group.modelData.events
                        delegate: EventCard {}
                    }
                }
            }
        }
    }

    // --- Componentes ---------------------------------------------------------------------------------

    component HeaderButton: RippleButton {
        id: headerButton
        property string symbol
        property bool spinning: false
        property string label: ""
        property string tooltip: ""
        implicitHeight: 36
        implicitWidth: label ? headerRow.implicitWidth + 24 : 36
        buttonRadius: Appearance.rounding.full
        colBackground: Appearance.m3colors.m3surfaceContainer
        colBackgroundHover: Appearance.m3colors.m3surfaceContainerHigh
        opacity: enabled || spinning ? 1 : 0.5
        contentItem: Item {
            RowLayout {
                id: headerRow
                anchors.centerIn: parent
                spacing: 6
                SpinningMaterialSymbol {
                    text: headerButton.symbol
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.m3colors.m3onSurface
                    spinning: headerButton.spinning
                }
                StyledText {
                    visible: headerButton.label !== ""
                    text: headerButton.label
                    color: Appearance.m3colors.m3onSurface
                }
            }
        }
        StyledToolTip {
            extraVisibleCondition: headerButton.tooltip !== ""
            text: headerButton.tooltip
        }
    }

    component DayCell: Rectangle {
        id: cell
        required property var info
        readonly property bool isSelected: cell.info.date === root.selectedIso
        readonly property bool isToday: cell.info.date === CalendarEvents.isoDate(root.today)
        readonly property bool inMonth: cell.info.today !== -1
        readonly property var events: CalendarEvents.eventsOn(cell.info.date)
        readonly property bool isHoliday: Holidays.holidaysOn(cell.info.date).length > 0
        // Cuántos chips entran debajo del número.
        readonly property int capacity: Math.max(0, Math.floor((height - 34) / 21))
        readonly property int shown: events.length > capacity ? Math.max(0, capacity - 1) : events.length

        radius: Appearance.rounding.small
        color: cellMouse.containsMouse ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.m3colors.m3surfaceContainer
        border.width: isSelected ? 2 : 0
        border.color: Appearance.colors.colPrimary
        opacity: inMonth ? 1 : 0.55

        MouseArea {
            id: cellMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.selectIso(cell.info.date)
        }

        ColumnLayout {
            anchors {
                fill: parent
                margins: 5
            }
            spacing: 2

            Rectangle {
                Layout.alignment: Qt.AlignLeft
                implicitWidth: Math.max(24, dayNumber.implicitWidth + 10)
                implicitHeight: 24
                radius: 12
                color: cell.isToday ? Appearance.colors.colPrimary : "transparent"
                StyledText {
                    id: dayNumber
                    anchors.centerIn: parent
                    text: cell.info.day
                    font.weight: (cell.isToday || cell.isHoliday) ? Font.DemiBold : Font.Normal
                    color: cell.isToday ? Appearance.colors.colOnPrimary : cell.isHoliday ? "#ff5449" : Appearance.m3colors.m3onSurface
                }
            }

            Repeater {
                model: cell.events.slice(0, cell.shown)
                delegate: EventChip {
                    day: cell.info.date
                }
            }

            StyledText {
                visible: cell.events.length > cell.shown
                Layout.leftMargin: 4
                text: Translation.tr("+%1 more").arg(cell.events.length - cell.shown)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }

            Item { Layout.fillHeight: true }
        }
    }

    // En la grilla: todo el día = barra de color; con hora = punto + hora + título.
    component EventChip: Rectangle {
        id: chip
        required property var modelData
        property string day // celda donde se muestra (un evento de varios días sale en varias)
        readonly property color eventColor: CalendarEvents.colorOf(modelData)
        Layout.fillWidth: true
        implicitHeight: 19
        radius: 4
        color: modelData.allDay ? ColorUtils.transparentize(eventColor, 0.25) : chipMouse.containsMouse ? Appearance.m3colors.m3surfaceContainerHighest : "transparent"

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.selectIso(chip.day);
                root.expandedUid = chip.modelData.uid;
            }
        }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 4
                rightMargin: 4
            }
            spacing: 4
            Rectangle {
                visible: !chip.modelData.allDay
                implicitWidth: 7
                implicitHeight: 7
                radius: 4
                color: chip.eventColor
            }
            StyledText {
                visible: !chip.modelData.allDay
                text: CalendarEvents.formatTime(CalendarEvents.startOf(chip.modelData))
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: CalendarEvents.titleOf(chip.modelData)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: chip.modelData.allDay ? Font.Medium : Font.Normal
                color: chip.modelData.allDay ? (ColorUtils.isDark(chip.eventColor) ? "white" : "black") : Appearance.m3colors.m3onSurface
            }
        }
    }

    // En el panel: tarjeta con hora, calendario y, al hacer clic, el detalle.
    component EventCard: Rectangle {
        id: card
        required property var modelData
        readonly property var ev: modelData
        readonly property var calendar: CalendarEvents.calendarOf(ev)
        readonly property bool expanded: root.expandedUid === ev.uid
        readonly property bool isPast: CalendarEvents.endOf(ev) < new Date()

        Layout.fillWidth: true
        implicitHeight: cardColumn.implicitHeight + 20
        radius: Appearance.rounding.small
        color: cardMouse.containsMouse && !card.expanded ? Appearance.m3colors.m3surfaceContainerHigh : Appearance.m3colors.m3surfaceContainer
        opacity: card.isPast ? 0.6 : 1

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expandedUid = card.expanded ? "" : card.ev.uid
        }

        Rectangle {
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
                margins: 8
            }
            width: 4
            radius: 2
            color: CalendarEvents.colorOf(card.ev)
        }

        ColumnLayout {
            id: cardColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                leftMargin: 22
                rightMargin: 12
                topMargin: 10
            }
            spacing: 3

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: CalendarEvents.titleOf(card.ev)
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.Medium
                color: Appearance.m3colors.m3onSurface
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: {
                    if (!card.ev.allDay) return CalendarEvents.timeLabel(card.ev);
                    // Varios días: "20 dic – 22 dic"
                    const start = CalendarEvents.startOf(card.ev);
                    const lastDay = new Date(CalendarEvents.endOf(card.ev).getTime() - 86400000);
                    if (lastDay <= start) return Translation.tr("All day");
                    return `${start.toLocaleDateString(root.calLocale, "d MMM")} – ${lastDay.toLocaleDateString(root.calLocale, "d MMM")}`;
                }
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                // Sin repetir cuando el calendario se llama como la cuenta (el principal de Google).
                text: card.calendar.name === card.calendar.account ? card.calendar.name : `${card.calendar.name} · ${card.calendar.account}`
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }

            // Detalle
            ColumnLayout {
                visible: card.expanded
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                RowLayout {
                    visible: card.ev.location !== ""
                    Layout.fillWidth: true
                    spacing: 6
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignTop
                        text: "location_on"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: card.ev.location
                        color: Appearance.m3colors.m3onSurface
                    }
                }
                TextEdit {
                    visible: card.ev.description !== ""
                    Layout.fillWidth: true
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    text: card.ev.description
                    color: Appearance.m3colors.m3onSurfaceVariant
                    selectionColor: Appearance.colors.colPrimaryContainer
                    font.family: Appearance.font.family.main
                    font.pixelSize: Appearance.font.pixelSize.small
                }
                RowLayout {
                    spacing: 6
                    RippleButtonWithIcon {
                        visible: card.ev.meetingUrl !== ""
                        materialIcon: "videocam"
                        mainText: Translation.tr("Join meeting")
                        colBackground: Appearance.colors.colPrimaryContainer
                        onClicked: Qt.openUrlExternally(card.ev.meetingUrl)
                    }
                    RippleButtonWithIcon {
                        materialIcon: "open_in_new"
                        mainText: Translation.tr("Open in Evolution")
                        colBackground: Appearance.m3colors.m3surfaceContainerHighest
                        onClicked: Quickshell.execDetached(["evolution", "-c", "calendar"])
                    }
                }
            }
        }
    }
}
