pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Calendar window (bar date/weather, double click on a sidebar day, ↗ on its card, event notices,
// `ipc call calendarEvents open <day>`). On the left the month with each day's events; on the
// right the chosen day's agenda, the next 30 days or the weather. Same style as Settings.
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
            readonly property string selectedIso: Qt.formatDate(selectedDate, "yyyy-MM-dd")
            readonly property date viewMonth: new Date(selectedDate.getFullYear(), selectedDate.getMonth(), 1)
            property string panelMode: "day"          // day | upcoming | weather
            property string expandedUid: ""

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
                function onCalendarRaise() { win.selectIso(GlobalState.calendarDay); win.panelMode = GlobalState.calendarPanel; raiseLater.start(); }
            }
            Timer { id: raiseLater; interval: 200; onTriggered: ShellWindows.raise(win.title) }
            Component.onCompleted: { selectIso(GlobalState.calendarDay); panelMode = GlobalState.calendarPanel; raiseLater.start(); }

            Shortcut { sequence: "Left"; onActivated: win.shiftDays(-1) }
            Shortcut { sequence: "Right"; onActivated: win.shiftDays(1) }
            Shortcut { sequence: "Up"; onActivated: win.shiftDays(-7) }
            Shortcut { sequence: "Down"; onActivated: win.shiftDays(7) }
            Shortcut { sequence: "PgUp"; onActivated: win.shiftMonths(-1) }
            Shortcut { sequence: "PgDown"; onActivated: win.shiftMonths(1) }
            Shortcut { sequences: ["T", "Home"]; onActivated: win.select(win.today) }
            Shortcut { sequences: ["Escape", "Ctrl+W"]; onActivated: GlobalState.calendarOpen = false }

            // ---------- title bar ----------
            Item {
                id: titleBar
                width: parent.width; height: Theme.s(52)
                WindowDragArea {}
                Row {
                    x: Theme.s(18); anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.s(10)
                    Icon { text: "calendar_month"; color: Theme.primary; size: Theme.s(20); anchors.verticalCenter: parent.verticalCenter }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Calendar"; color: Theme.textHi; font.pixelSize: Theme.s(14.5); font.weight: Font.DemiBold }
                    Item { width: Theme.s(12); height: 1 }
                    BarButton {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                        Icon { text: "today"; size: Theme.s(16); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "Today"; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: win.select(win.today)
                    }
                    BarButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); tooltip: "Previous month · PgUp"
                        Icon { text: "chevron_left"; size: Theme.s(20) } onClicked: win.shiftMonths(-1) }
                    BarButton { anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); tooltip: "Next month · PgDown"
                        Icon { text: "chevron_right"; size: Theme.s(20) } onClicked: win.shiftMonths(1) }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(win.viewMonth, "MMMM yyyy"); color: Theme.textHi; font.pixelSize: Theme.s(18); font.weight: Font.Medium }
                }
                Row {
                    anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    spacing: Theme.s(4)
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: Theme.s(6)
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
            Rectangle {
                id: monthCard
                anchors { top: titleBar.bottom; left: parent.left; bottom: parent.bottom; right: side.left; margins: Theme.s(14); rightMargin: Theme.s(10) }
                radius: Theme.radiusCard
                color: Theme.layer1
                border.width: 1; border.color: Theme.line

                Row {
                    id: weekdays
                    x: Theme.s(8); y: Theme.s(8)
                    width: parent.width - Theme.s(16)
                    Repeater {
                        model: 7
                        // 5 Jan 2026 was a Monday
                        Label { required property int index; width: weekdays.width / 7; horizontalAlignment: Text.AlignHCenter
                            text: Qt.formatDate(new Date(2026, 0, 5 + index), "ddd"); color: Theme.textDim; font.pixelSize: Theme.s(11.5); font.weight: Font.Medium }
                    }
                }
                Grid {
                    id: monthGrid
                    anchors { top: weekdays.bottom; topMargin: Theme.s(6); left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.s(8) }
                    columns: 7
                    spacing: Theme.s(4)
                    readonly property real cw: (width - spacing * 6) / 7
                    readonly property real ch: (height - spacing * 5) / 6
                    Repeater {
                        model: win.cells
                        delegate: DayCell {
                            required property var modelData
                            required property int index
                            filled: Math.floor(index / 7) < win.weeksFilled
                            width: monthGrid.cw; height: monthGrid.ch
                            date: modelData
                            inMonth: modelData.getMonth() === win.viewMonth.getMonth()
                            isToday: iso === Qt.formatDate(win.today, "yyyy-MM-dd")
                            isSelected: iso === win.selectedIso
                            onPicked: win.select(modelData)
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

            // ---------- side panel ----------
            Rectangle {
                id: side
                anchors { top: titleBar.bottom; right: parent.right; bottom: parent.bottom; margins: Theme.s(14) }
                width: Math.min(Theme.s(420), Math.max(Theme.s(320), win.width * 0.3))
                radius: Theme.radiusCard
                color: Theme.layer1
                border.width: 1; border.color: Theme.line

                Segmented {
                    id: modes
                    x: Theme.s(12); y: Theme.s(12)
                    options: [{ value: "day", label: "Day", icon: "calendar_view_day" }, { value: "upcoming", label: "Upcoming", icon: "event_upcoming" }, { value: "weather", label: "Weather", icon: "partly_cloudy_day" }]
                    value: win.panelMode
                    onPicked: v => win.panelMode = v
                }

                Flickable {
                    id: agenda
                    anchors { top: modes.bottom; topMargin: Theme.s(12); left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.s(12) }
                    clip: true
                    contentHeight: ({ day: dayCol, upcoming: upcomingCol, weather: weatherCol })[win.panelMode].implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    // Agenda of the chosen day
                    Column {
                        id: dayCol
                        visible: win.panelMode === "day"
                        width: agenda.width
                        spacing: Theme.s(6)
                        readonly property var events: CalendarEvents.eventsOn(win.selectedIso)
                        Label { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; bottomPadding: Theme.s(4)
                            text: (win.selectedIso === Qt.formatDate(win.today, "yyyy-MM-dd") ? "Today · " : "") + Qt.formatDate(win.selectedDate, "dddd d MMMM yyyy")
                            color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.Medium }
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
                            visible: dayCol.events.length === 0
                            width: parent.width; topPadding: Theme.s(24); horizontalAlignment: Text.AlignHCenter
                            text: CalendarEvents.syncing && CalendarEvents.events.length === 0 ? "Syncing…"
                                : CalendarEvents.accounts.length === 0 ? "Add your accounts in Evolution" : "No events"
                            color: Theme.textDim
                        }
                        Repeater {
                            model: dayCol.events
                            delegate: EventCard {
                                required property var modelData
                                ev: modelData
                                expanded: win.expandedUid === modelData.uid
                                onToggled: win.expandedUid = expanded ? "" : modelData.uid
                            }
                        }
                    }

                    // Next 30 days, by day
                    Column {
                        id: upcomingCol
                        visible: win.panelMode === "upcoming"
                        width: agenda.width
                        spacing: Theme.s(6)
                        readonly property var groups: {
                            if (win.panelMode !== "upcoming") return [];
                            const byDay = {};
                            const groupFor = date => {
                                const iso = Qt.formatDate(date, "yyyy-MM-dd");
                                return byDay[iso] = byDay[iso] ?? { iso: iso, date: date, holidays: [], events: [] };
                            };
                            for (const ev of CalendarEvents.upcoming(200, 30)) {
                                const start = CalendarEvents.startOf(ev);
                                groupFor(start < win.today ? win.today : start).events.push(ev);
                            }
                            for (let i = 0; i < 30; i++) {
                                const date = new Date(win.today.getFullYear(), win.today.getMonth(), win.today.getDate() + i);
                                const names = Holidays.on(Qt.formatDate(date, "yyyy-MM-dd"));
                                if (names.length > 0) groupFor(date).holidays = names;
                            }
                            return Object.values(byDay).sort((a, b) => a.iso.localeCompare(b.iso));
                        }
                        function dayLabel(date) {
                            const diff = Math.round((new Date(date.getFullYear(), date.getMonth(), date.getDate()) - win.today) / 86400000);
                            const text = Qt.formatDate(date, "dddd d MMMM");
                            return diff === 0 ? "Today · " + text : diff === 1 ? "Tomorrow · " + text : text;
                        }
                        Label {
                            visible: upcomingCol.groups.length === 0
                            width: parent.width; topPadding: Theme.s(24); horizontalAlignment: Text.AlignHCenter
                            text: "Nothing in the next 30 days"; color: Theme.textDim
                        }
                        Repeater {
                            model: upcomingCol.groups
                            delegate: Column {
                                id: group
                                required property var modelData
                                width: upcomingCol.width
                                spacing: Theme.s(6)
                                Label {
                                    topPadding: Theme.s(6)
                                    text: upcomingCol.dayLabel(group.modelData.date)
                                    color: Theme.primary; font.weight: Font.Medium
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { win.selectIso(group.modelData.iso); win.panelMode = "day"; } }
                                }
                                Repeater {
                                    model: group.modelData.holidays
                                    Row {
                                        required property string modelData
                                        spacing: Theme.s(8)
                                        Icon { text: "celebration"; size: Theme.s(18); color: Theme.error }
                                        Label { text: parent.modelData; color: Theme.error }
                                    }
                                }
                                Repeater {
                                    model: group.modelData.events
                                    delegate: EventCard {
                                        required property var modelData
                                        ev: modelData
                                        expanded: win.expandedUid === modelData.uid
                                        onToggled: win.expandedUid = expanded ? "" : modelData.uid
                                    }
                                }
                            }
                        }
                    }

                    // Weather: now, next 24 h and next 7 days
                    Column {
                        id: weatherCol
                        visible: win.panelMode === "weather"
                        width: agenda.width
                        spacing: Theme.s(10)
                        readonly property var hours: win.panelMode !== "weather" ? [] : Weather.hourly.filter((_, i) => i % 3 === 0)
                        readonly property int weekMin: Math.min(...Weather.daily.map(d => d.min))
                        readonly property int weekMax: Math.max(...Weather.daily.map(d => d.max))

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
                            delegate: Item {
                                id: day
                                required property var modelData
                                required property int index
                                width: weatherCol.width
                                height: Theme.s(34)
                                Label { id: dayName; width: Theme.s(84); anchors.verticalCenter: parent.verticalCenter
                                    text: day.index === 0 ? "Today" : Qt.formatDate(day.modelData.date, "ddd d"); color: day.index === 0 ? Theme.textHi : Theme.text }
                                WeatherIcon { id: dayIcon; anchors { left: dayName.right; verticalCenter: parent.verticalCenter }
                                    name: day.modelData.icon; size: Theme.s(20); color: Theme.tertiary }
                                Label { id: dayRain; width: Theme.s(44); anchors { left: dayIcon.right; leftMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                                    text: day.modelData.rain >= 30 ? day.modelData.rain + "%" : ""; color: Theme.primary; font.pixelSize: Theme.s(11.5) }
                                Label { id: dayMin; width: Theme.s(34); horizontalAlignment: Text.AlignRight; anchors { left: dayRain.right; verticalCenter: parent.verticalCenter }
                                    text: day.modelData.min + "°"; color: Theme.textDim }
                                Label { id: dayMax; width: Theme.s(34); horizontalAlignment: Text.AlignRight; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    text: day.modelData.max + "°"; color: Theme.textHi }
                                // The day's range within the week's range
                                Rectangle {
                                    id: track
                                    anchors { left: dayMin.right; right: dayMax.left; margins: Theme.s(10); verticalCenter: parent.verticalCenter }
                                    height: Theme.s(4); radius: height / 2
                                    color: Theme.layer3
                                    readonly property real span: Math.max(1, weatherCol.weekMax - weatherCol.weekMin)
                                    function xOf(t) { return Math.max(0, Math.min(width, width * (t - weatherCol.weekMin) / span)); }
                                    // Colored by real temperature (Weather.tempColor): each segment in the color of its degrees
                                    Rectangle {
                                        id: dayFill
                                        readonly property real lo: day.modelData.min
                                        readonly property real hi: day.modelData.max
                                        function at(p) { return Weather.tempColor(lo + (hi - lo) * p); }
                                        x: track.xOf(lo)
                                        width: Math.max(track.height, track.xOf(hi) - x)
                                        height: parent.height; radius: parent.radius
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0; color: dayFill.at(0) }
                                            GradientStop { position: 0.25; color: dayFill.at(0.25) }
                                            GradientStop { position: 0.5; color: dayFill.at(0.5) }
                                            GradientStop { position: 0.75; color: dayFill.at(0.75) }
                                            GradientStop { position: 1; color: dayFill.at(1) }
                                        }
                                    }
                                    // Now: the current temperature on today's bar
                                    Rectangle {
                                        visible: day.index === 0
                                        width: Theme.s(15); height: width; radius: width / 2   // 10 px white + background ring
                                        x: Math.round(track.xOf(Weather.temperature) - width / 2)
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: "white"
                                        border.width: Theme.s(2.5); border.color: Theme.layer1
                                    }
                                }
                            }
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
