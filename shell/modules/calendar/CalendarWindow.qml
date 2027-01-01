pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Calendar window (bar date/weather, double click on a sidebar day, ↗ on its card, event notices,
// `ipc call calendarEvents open <day>`). On the left the month with each day's events; on the
// right the chosen day, what's coming and the weather. Week and Agenda replace the month; New event opens a form. Same style as Settings.
Scope {
    LazyLoader {
        active: GlobalState.calendarOpen

        FloatingWindow {
            id: win
            title: "Shell Calendar"
            implicitWidth: Math.round((Screens.main?.width ?? 2560) * 0.6)
            implicitHeight: Math.round((Screens.main?.height ?? 1440) * 0.72)
            minimumSize: Qt.size(Theme.s(820), Theme.s(560))
            visible: true
            color: Theme.bg
            onClosed: GlobalState.calendarOpen = false

            SystemClock { id: clock; precision: SystemClock.Minutes }
            readonly property date today: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate())
            property date selectedDate: today
            readonly property string selectedIso: Qt.formatDateTime(selectedDate, "yyyy-MM-dd")
            readonly property date viewMonth: new Date(selectedDate.getFullYear(), selectedDate.getMonth(), 1)
            readonly property string todayIso: Qt.formatDateTime(today, "yyyy-MM-dd")
            property string panelMode: "day"          // day | weather
            property bool routineOpen: false
            property string expandedUid: ""
            readonly property string view: Config.options.calendar.view       // month | week | agenda
            function setView(v) { Config.options.calendar.view = v; agendaFrom = agendaStart(); }
            readonly property date monday: new Date(selectedDate.getFullYear(), selectedDate.getMonth(), selectedDate.getDate() - (selectedDate.getDay() + 6) % 7)
            // The agenda starts where you navigate to, not on each click: choosing one of its days can't move the list
            property date agendaFrom: today
            function agendaStart() { return selectedDate.getTime() > today.getTime() || viewMonth.getMonth() !== today.getMonth() || viewMonth.getFullYear() !== today.getFullYear() ? selectedDate : today; }
            function go(n) { if (view === "week") shiftDays(n * 7); else shiftMonths(n); agendaFrom = agendaStart(); }
            function goToday() { select(today); agendaFrom = today; }
            readonly property string heading: {
                if (view !== "week") return Qt.formatDateTime(viewMonth, "MMMM yyyy");
                const last = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + 6);
                return `${Qt.formatDateTime(monday, "MMM d")} – ${Qt.formatDateTime(last, last.getMonth() === monday.getMonth() ? "d, yyyy" : "MMM d, yyyy")}`;
            }

            // 42 days from the Monday of the week of the 1st: always 6 rows
            readonly property var cells: {
                const first = viewMonth, startDow = (first.getDay() + 6) % 7, out = [];
                for (let i = 0; i < 42; i++) out.push(new Date(first.getFullYear(), first.getMonth(), 1 - startDow + i));
                return out;
            }

            // Opening: the empty grid first and then its events, one week at a time (all at once froze the shell ~200 ms)
            property int weeksFilled: 0
            Timer { interval: 12; repeat: true; running: win.weeksFilled < 6; onTriggered: win.weeksFilled++ }

            function select(d) { selectedDate = d; expandedUid = ""; }
            function selectIso(iso) { if (/^\d{4}-\d{2}-\d{2}$/.test(iso ?? "")) select(new Date(iso + "T00:00")); }
            function shiftDays(n) { select(new Date(selectedDate.getFullYear(), selectedDate.getMonth(), selectedDate.getDate() + n)); }
            function shiftMonths(n) {
                const target = new Date(selectedDate.getFullYear(), selectedDate.getMonth() + n, 1);
                const last = new Date(target.getFullYear(), target.getMonth() + 1, 0).getDate();
                select(new Date(target.getFullYear(), target.getMonth(), Math.min(selectedDate.getDate(), last)));
            }
            onViewMonthChanged: Holidays.ensureYear(viewMonth.getFullYear())

            Connections {
                target: GlobalState
                function onCalendarRaise() { win.selectIso(GlobalState.calendarDay); win.agendaFrom = win.agendaStart(); win.panelMode = GlobalState.calendarPanel; raiseLater.start(); }
            }
            Timer { id: raiseLater; interval: 200; onTriggered: ShellWindows.raise(win.title) }
            Component.onCompleted: { selectIso(GlobalState.calendarDay); agendaFrom = agendaStart(); panelMode = GlobalState.calendarPanel; raiseLater.start(); }

            Shortcut { enabled: !form.open; sequence: "Left"; onActivated: win.shiftDays(-1) }
            Shortcut { enabled: !form.open; sequence: "Right"; onActivated: win.shiftDays(1) }
            Shortcut { enabled: !form.open; sequence: "Up"; onActivated: win.shiftDays(-7) }
            Shortcut { enabled: !form.open; sequence: "Down"; onActivated: win.shiftDays(7) }
            Shortcut { enabled: !form.open; sequence: "PgUp"; onActivated: win.go(-1) }
            Shortcut { enabled: !form.open; sequence: "PgDown"; onActivated: win.go(1) }
            Shortcut { enabled: !form.open; sequences: ["T", "Home"]; onActivated: win.goToday() }
            Shortcut { enabled: !form.open; sequence: "M"; onActivated: win.setView("month") }
            Shortcut { enabled: !form.open; sequence: "W"; onActivated: win.setView("week") }
            Shortcut { enabled: !form.open; sequence: "A"; onActivated: win.setView("agenda") }
            Shortcut { enabled: !form.open; sequence: "N"; onActivated: form.start(win.selectedDate, -1) }
            Shortcut { sequences: ["Escape", "Ctrl+W"]; onActivated: form.open ? form.close() : GlobalState.calendarOpen = false }

            // ---------- title bar ----------
            Item {
                id: titleBar
                width: parent.width; height: Theme.s(52)
                WindowDragArea {}
                Row {
                    x: Theme.s(18); anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.s(10)
                    BarButton {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                        Icon { text: "today"; size: Theme.s(16); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "Today"; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: win.goToday()
                    }
                    BarButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); tooltip: (win.view === "week" ? "Previous week" : "Previous month") + " · PgUp"
                        Icon { text: "chevron_left"; size: Theme.s(20) } onClicked: win.go(-1) }
                    BarButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); tooltip: (win.view === "week" ? "Next week" : "Next month") + " · PgDown"
                        Icon { text: "chevron_right"; size: Theme.s(20) } onClicked: win.go(1) }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: win.heading; color: Theme.textHi; font.pixelSize: Theme.s(18); font.weight: Font.Medium }
                }
                Row {
                    anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    spacing: Theme.s(4)
                    Label {
                        visible: win.width > Theme.s(1120)
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: Theme.s(10)
                        color: Theme.textDim; font.pixelSize: Theme.s(12)
                        text: {
                            clock.date;
                            if (CalendarEvents.syncing) return "Syncing…";
                            if (CalendarEvents.accounts.length === 0) return "No accounts connected";
                            if (!CalendarEvents.syncedAt) return "";
                            const minutes = Math.floor((Date.now() - CalendarEvents.syncedAt) / 60000);
                            return minutes < 1 ? "Synced just now" : minutes < 60 ? `Synced ${minutes} min ago` : `Synced ${Math.floor(minutes / 60)} h ago`;
                        }
                    }
                    Segmented { anchors.verticalCenter: parent.verticalCenter; value: win.view; onPicked: v => win.setView(v)
                        options: [{ value: "month", label: "Month" }, { value: "week", label: "Week" }, { value: "agenda", label: "Agenda" }] }
                    Item { width: Theme.s(4); height: 1 }
                    BarButton {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2; tooltip: "N"
                        Icon { text: "add"; size: Theme.s(17); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "New event"; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: form.start(win.selectedDate, -1)
                    }
                    BarButton {
                        visible: CalendarEvents.accounts.length > 0
                        enabled: !CalendarEvents.syncing
                        anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(34); implicitHeight: Theme.s(30); tooltip: "Sync now"
                        Icon { visible: !CalendarEvents.syncing; text: "sync"; size: Theme.s(18); color: Theme.textDim }
                        Spinner { visible: CalendarEvents.syncing; size: Theme.s(18); color: Theme.textDim }
                        onClicked: CalendarEvents.sync(true)
                    }
                    BarButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(34); implicitHeight: Theme.s(30); tooltip: "Accounts and colors"
                        Icon { text: "settings"; size: Theme.s(18); color: Theme.textDim } onClicked: GlobalState.openSettings("calendar") }
                    Rectangle { width: 1; height: Theme.s(18); color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                    WinButton { icon: "remove"; tooltip: "Minimize"; onClicked: ShellWindows.minimize(win.title) }
                    WinButton { icon: "crop_square"; tooltip: "Maximize"; onClicked: ShellWindows.toggleMaximized(win.title) }
                    WinButton { icon: "close"; danger: true; onClicked: GlobalState.calendarOpen = false }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            }

            // ---------- month ----------
            Item {
                id: month
                visible: win.view === "month"
                anchors { top: titleBar.bottom; left: parent.left; bottom: parent.bottom; right: side.left }

                Row {
                    id: weekdays
                    width: parent.width; height: Theme.s(32)
                    Repeater {
                        model: 7
                        // 5 Jan 2026 was a Monday
                        Label { required property int index; width: weekdays.width / 7; height: parent.height; horizontalAlignment: Text.AlignHCenter
                            text: Qt.formatDateTime(new Date(2026, 0, 5 + index), "ddd"); color: Theme.textDim; font.pixelSize: Theme.s(12) }
                    }
                }
                Grid {
                    id: monthGrid
                    anchors { top: weekdays.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
                    columns: 7
                    Repeater {
                        model: month.visible ? win.cells : []
                        delegate: DayCell {
                            required property var modelData
                            required property int index
                            filled: Math.floor(index / 7) < win.weeksFilled
                            width: monthGrid.width / 7; height: monthGrid.height / 6
                            date: modelData
                            weekend: index % 7 > 4
                            first: index % 7 === 0
                            inMonth: modelData.getMonth() === win.viewMonth.getMonth()
                            isToday: iso === win.todayIso
                            isSelected: iso === win.selectedIso
                            onPicked: { win.select(modelData); win.panelMode = "day"; }
                            onEventPicked: uid => { win.select(modelData); win.panelMode = "day"; win.expandedUid = uid; }
                        }
                    }
                }
                // All devices: on Wayland the mouse wheel comes as a touchpad, and by default only mice count. One month per notch
                WheelHandler {
                    property real turned: 0
                    acceptedDevices: PointerDevice.AllDevices
                    onWheel: ev => {
                        turned += ev.angleDelta.y;
                        const notches = Math.trunc(turned / 120);
                        if (notches) { win.shiftMonths(-notches); turned -= notches * 120; }
                    }
                }
            }

            Loader {
                anchors.fill: month
                active: win.view === "week"
                sourceComponent: WeekView {
                    monday: win.monday; selectedIso: win.selectedIso; todayIso: win.todayIso; now: clock.date
                    onPicked: day => { win.select(day); win.panelMode = "day"; }
                    onEventPicked: (day, uid) => { win.select(day); win.panelMode = "day"; win.expandedUid = uid; }
                    onSlotPicked: (day, hour) => form.start(day, hour)
                }
            }
            Loader {
                anchors.fill: month
                active: win.view === "agenda"
                sourceComponent: AgendaView {
                    from: win.agendaFrom; todayIso: win.todayIso; selectedIso: win.selectedIso; expandedUid: win.expandedUid
                    onPicked: day => { win.select(day); win.panelMode = "day"; }
                    onEventPicked: (day, uid) => { win.select(day); win.expandedUid = uid; }
                }
            }
            NewEvent { id: form; parent: win.contentItem; onCreated: day => { win.select(day); win.agendaFrom = win.agendaStart(); } }

            // ---------- side panel: the weather in a line, the chosen day and what's coming ----------
            Item {
                id: side
                anchors { top: titleBar.bottom; right: parent.right; bottom: parent.bottom }
                width: Math.min(Theme.s(400), Math.max(Theme.s(310), win.width * 0.26))
                Rectangle { width: 1; height: parent.height; color: Theme.line }

                // A click opens the forecast; there, it goes back to the day
                Rectangle {
                    id: weatherLine
                    visible: Weather.ready || win.panelMode === "weather"
                    x: Theme.s(10); y: Theme.s(10)
                    width: parent.width - x * 2; height: visible ? Theme.s(56) : 0
                    radius: Theme.radiusControl
                    color: weatherArea.containsMouse ? Theme.layer2 : "transparent"
                    readonly property bool open: win.panelMode === "weather"
                    Icon { id: backIcon; visible: weatherLine.open; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: "arrow_back"; size: Theme.s(20) }
                    Label { visible: weatherLine.open; anchors { left: backIcon.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        text: "Weather"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
                    Row {
                        visible: !weatherLine.open
                        x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.s(12)
                        WeatherIcon { id: lineIcon; name: Weather.icon; size: Theme.s(34); anchors.verticalCenter: parent.verticalCenter }
                        Label { id: lineTemp; text: Weather.temperature + "°"; color: Theme.textHi; font.pixelSize: Theme.s(24); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: weatherLine.width - lineIcon.width - lineTemp.width - Theme.s(70)
                            Label { width: parent.width; text: Weather.description; color: Theme.textHi }
                            Label { width: parent.width; text: `Rain ${Weather.rainChance}% · feels like ${Weather.feelsLike}°`; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                        }
                    }
                    Icon { visible: !weatherLine.open; anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: "chevron_right"; size: Theme.s(18); color: Theme.textDim }
                    MouseArea { id: weatherArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.panelMode = weatherLine.open ? "day" : "weather" }
                }

                Flickable {
                    id: agenda
                    anchors { top: weatherLine.bottom; topMargin: Theme.s(10); left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.s(20); rightMargin: Theme.s(20) }
                    clip: true
                    contentHeight: (win.panelMode === "weather" ? weatherCol : dayCol).implicitHeight + Theme.s(16)
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: dayCol
                        visible: win.panelMode !== "weather"
                        width: agenda.width
                        spacing: Theme.s(4)
                        readonly property var events: CalendarEvents.eventsOn(win.selectedIso)
                        readonly property var special: events.filter(ev => !CalendarEvents.isRoutine(ev))
                        readonly property var routine: events.filter(ev => CalendarEvents.isRoutine(ev))
                        readonly property bool routineShown: win.routineOpen || routine.some(ev => ev.uid === win.expandedUid)
                        // Out of the routine, in the next 30 days
                        readonly property var coming: {
                            clock.date;
                            return CalendarEvents.upcoming(400, 30).filter(ev => !CalendarEvents.isRoutine(ev)
                                && CalendarEvents.isoDate(CalendarEvents.startOf(ev)) !== win.selectedIso).slice(0, 12);
                        }
                        function dayLabel(date) {
                            const diff = Math.round((new Date(date.getFullYear(), date.getMonth(), date.getDate()) - win.today) / 86400000);
                            return diff <= 0 ? "Today" : diff === 1 ? "Tomorrow" : Qt.formatDateTime(date, "ddd, MMM d");
                        }

                        Label { text: (win.selectedIso === win.todayIso ? "Today" : Qt.formatDateTime(win.selectedDate, "MMMM yyyy")); color: Theme.textDim; font.pixelSize: Theme.s(12) }
                        Label { text: Qt.formatDateTime(win.selectedDate, "dddd d"); color: Theme.textHi; font.pixelSize: Theme.s(20); font.weight: Font.DemiBold; bottomPadding: Theme.s(4) }
                        Repeater {
                            model: Holidays.on(win.selectedIso)
                            Row {
                                required property string modelData
                                spacing: Theme.s(8)
                                Icon { text: "celebration"; size: Theme.s(18); color: Theme.error }
                                Label { text: parent.modelData; color: Theme.error }
                            }
                        }
                        Label {
                            visible: dayCol.special.length === 0
                            topPadding: Theme.s(4); bottomPadding: Theme.s(8)
                            text: CalendarEvents.syncing && CalendarEvents.events.length === 0 ? "Syncing…"
                                : CalendarEvents.accounts.length === 0 ? "Add your accounts in Evolution" : dayCol.routine.length ? "Only the routine" : "Nothing planned"
                            color: Theme.textDim
                        }
                        Repeater {
                            model: dayCol.special
                            delegate: EventCard {
                                required property var modelData
                                ev: modelData
                                expanded: win.expandedUid === modelData.uid
                                onToggled: win.expandedUid = expanded ? "" : modelData.uid
                            }
                        }
                        // What repeats, folded
                        Rectangle {
                            visible: dayCol.routine.length > 0
                            width: parent.width; height: Theme.s(36)
                            radius: Theme.radiusControl
                            color: routineArea.containsMouse ? Theme.layer2 : "transparent"
                            Icon { id: routineIcon; x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; text: "repeat"; size: Theme.s(16); color: Theme.textDim }
                            Label { anchors { left: routineIcon.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                                text: `Routine: ${dayCol.routine.length} event${dayCol.routine.length === 1 ? "" : "s"}`; color: Theme.textDim }
                            Icon { anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                                text: dayCol.routineShown ? "expand_less" : "expand_more"; size: Theme.s(18); color: Theme.textDim }
                            MouseArea { id: routineArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { const open = !dayCol.routineShown; win.expandedUid = ""; win.routineOpen = open; } }
                        }
                        Repeater {
                            model: dayCol.routineShown ? dayCol.routine : []
                            delegate: EventCard {
                                required property var modelData
                                ev: modelData
                                expanded: win.expandedUid === modelData.uid
                                onToggled: win.expandedUid = expanded ? "" : modelData.uid
                            }
                        }

                        // In the agenda it would repeat the list beside it
                        Item {
                            visible: win.view !== "agenda"
                            width: parent.width; height: Theme.s(25)
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 1; color: Theme.line }
                        }
                        Label { visible: win.view !== "agenda"; text: "Coming up"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold; bottomPadding: Theme.s(4) }
                        Label { visible: win.view !== "agenda" && dayCol.coming.length === 0; text: "Nothing in the next 30 days"; color: Theme.textDim }
                        Repeater {
                            model: win.view === "agenda" ? [] : dayCol.coming
                            delegate: EventCard {
                                required property var modelData
                                ev: modelData
                                day: dayCol.dayLabel(CalendarEvents.startOf(modelData))
                                onToggled: { win.select(CalendarEvents.startOf(modelData)); win.expandedUid = modelData.uid; }
                            }
                        }
                    }

                    // Weather: now, next 24 h and next 7 days
                    Column {
                        id: weatherCol
                        visible: win.panelMode === "weather"
                        width: agenda.width
                        spacing: Theme.s(10)
                        readonly property var hours: win.panelMode !== "weather" ? [] : Weather.hourly.filter((_, i) => i % 3 === 0).slice(0, 7)

                        Label {
                            visible: !Weather.ready
                            width: parent.width; topPadding: Theme.s(24); horizontalAlignment: Text.AlignHCenter
                            text: Weather.city ? "Loading weather…" : "No city set (weather.city)"
                            color: Theme.textDim
                        }

                        // Now
                        Rectangle {
                            visible: Weather.ready
                            width: parent.width
                            height: nowRow.implicitHeight + Theme.s(28)
                            radius: Theme.radiusCard
                            color: Theme.layer2
                            border.width: 1; border.color: Theme.line
                            Row {
                                id: nowRow
                                x: Theme.s(16); anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.s(14)
                                WeatherIcon { id: nowIcon; name: Weather.icon; size: Theme.s(56); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
                                Column {
                                    width: weatherCol.width - nowIcon.width - Theme.s(46)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Theme.s(2)
                                    Label { width: parent.width; text: Weather.temperature + "°C"; color: Theme.textHi; font.pixelSize: Theme.s(34); font.weight: Font.Medium }
                                    Label { width: parent.width; text: Weather.description + " · Feels like " + Weather.feelsLike + "°" }
                                    Label { width: parent.width; text: Weather.place || Weather.city; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                                }
                            }
                        }

                        Grid {
                            id: stats
                            visible: Weather.ready
                            width: parent.width
                            columns: 2
                            columnSpacing: Theme.s(8); rowSpacing: Theme.s(8)
                            Repeater {
                                model: [
                                    { icon: "humidity_percentage", label: "Humidity", value: Weather.humidity + "%" },
                                    { icon: "air", label: "Wind", value: Weather.wind + " km/h" },
                                    { icon: "umbrella", label: "Rain today", value: Weather.rainChance + "%" },
                                    { icon: "sunny", label: "UV index", value: Weather.uvIndex.toFixed(1) },
                                    { icon: "wb_twilight", label: "Sunrise", value: Weather.sunrise },
                                    { icon: "nights_stay", label: "Sunset", value: Weather.sunset }
                                ]
                                delegate: Rectangle {
                                    id: stat
                                    required property var modelData
                                    width: (stats.width - stats.columnSpacing) / 2
                                    height: Theme.s(50)
                                    radius: Theme.radiusControl
                                    color: Theme.layer2
                                    Row {
                                        x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter
                                        spacing: Theme.s(10)
                                        Icon { text: stat.modelData.icon; size: Theme.s(20); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            Label { text: stat.modelData.label; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                                            Label { text: stat.modelData.value; color: Theme.textHi; font.weight: Font.Medium }
                                        }
                                    }
                                }
                            }
                        }

                        Label { visible: Weather.ready; topPadding: Theme.s(6); text: "Next 24 hours"; color: Theme.primary; font.weight: Font.Medium }
                        Rectangle {
                            visible: Weather.ready
                            width: parent.width
                            height: hourRow.implicitHeight + Theme.s(20)
                            radius: Theme.radiusCard
                            color: Theme.layer2
                            Row {
                                id: hourRow
                                anchors.verticalCenter: parent.verticalCenter
                                Repeater {
                                    model: weatherCol.hours
                                    delegate: Column {
                                        id: hour
                                        required property var modelData
                                        required property int index
                                        width: weatherCol.width / Math.max(1, weatherCol.hours.length)
                                        spacing: Theme.s(4)
                                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.index === 0 ? "Now" : Qt.formatTime(hour.modelData.time, "HH:mm"); color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                                        WeatherIcon { anchors.horizontalCenter: parent.horizontalCenter; name: hour.modelData.icon; size: Theme.s(22); color: Theme.tertiary }
                                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp + "°"; color: Theme.textHi }
                                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.rain + "%"; color: hour.modelData.rain >= 30 ? Theme.primary : Theme.textDim; font.pixelSize: Theme.s(11) }
                                    }
                                }
                            }
                        }

                        Label { visible: Weather.ready; topPadding: Theme.s(6); text: "Next 7 days"; color: Theme.primary; font.weight: Font.Medium }
                        Repeater {
                            model: Weather.ready && win.panelMode === "weather" ? Weather.daily : []
                            delegate: DayForecast { width: weatherCol.width }
                        }

                        Label {
                            visible: Weather.ready
                            width: parent.width; topPadding: Theme.s(4); horizontalAlignment: Text.AlignRight
                            text: "Updated " + Qt.formatTime(Weather.updated, "HH:mm") + " · Open-Meteo"
                            color: Theme.textDim; font.pixelSize: Theme.s(11)
                        }
                    }
                }
            }
        }
    }
}
