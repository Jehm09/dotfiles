pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Events from Evolution's calendars. Accounts are added in Evolution;
// scripts/calendar/calendar_sync.py dumps their events to accounts.json and events.json. This service
// reads them, resyncs every `calendar.syncMinutes` and notifies `calendar.notifyMinutes` before each event.
Singleton {
    id: root
    function load() {}   // shell.qml calls it at startup: without it sync and reminders waited until the sidebar was opened

    // With ./dev alongside, the usual shell keeps syncing and notifying: don't duplicate
    readonly property bool owner: Quickshell.env("SHELL_DEV_ALONGSIDE") !== "1"
    readonly property var options: Config.options.calendar

    property var accounts: []
    property var events: []
    property real syncedAt: 0
    readonly property bool syncing: syncProc.running

    // "cuenta|calendario" → { color, name, account, enabled }
    readonly property var calendars: {
        const result = {};
        for (const account of accounts)
            for (const cal of account.calendars ?? [])
                result[`${account.id}|${cal.id}`] = { color: cal.color || cal.providerColor || "", name: cal.name, account: account.email, enabled: cal.enabled };
        return result;
    }
    readonly property var visibleEvents: events.filter(ev => calendars[`${ev.account}|${ev.calendar}`]?.enabled)

    // "YYYY-MM-DD" → that day's events (all-day first, then by time); multi-day events on each day
    readonly property var byDate: {
        const result = {};
        for (const ev of visibleEvents) {
            const start = startOf(ev), end = endOf(ev);
            const day = new Date(start.getFullYear(), start.getMonth(), start.getDate());
            // Exclusive end: an event ending at 00:00 doesn't take the next day
            for (let i = 0; i < 62 && (day < end || i === 0); i++) {
                const key = isoDate(day);
                (result[key] = result[key] ?? []).push(ev);
                day.setDate(day.getDate() + 1);
            }
        }
        for (const key of Object.keys(result))
            result[key].sort((a, b) => (b.allDay - a.allDay) || (startOf(a) - startOf(b)));
        return result;
    }

    function isoDate(d) { return Qt.formatDateTime(d, "yyyy-MM-dd"); }
    // All-day ones come as "YYYY-MM-DD" (local time); the rest in UTC with Z
    function parse(value, allDay) {
        if (!allDay) return new Date(value);
        const [y, m, d] = value.split("-").map(Number);
        return new Date(y, m - 1, d);
    }
    function startOf(ev) { return parse(ev.start, ev.allDay); }
    function endOf(ev) { return parse(ev.end, ev.allDay); }
    function eventsOn(isoDay) { return byDate[isoDay] ?? []; }
    function colorOf(ev) { return calendars[`${ev.account}|${ev.calendar}`]?.color || Theme.primary; }
    function calendarOf(ev) { return calendars[`${ev.account}|${ev.calendar}`] ?? { name: "", account: "" }; }
    function titleOf(ev) { return ev.title || "(No title)"; }
    function timeLabel(ev) {
        if (ev.allDay) return "All day";
        return `${Qt.formatTime(startOf(ev), "hh:mm")} – ${Qt.formatTime(endOf(ev), "hh:mm")}`;
    }

    // Titles that repeat (a daily, a weekly): more than twice within a month from today
    readonly property var routineTitles: {
        const count = {}, now = Date.now();
        for (const ev of visibleEvents) if (Math.abs(startOf(ev) - now) < 31 * 86400000) count[ev.title] = (count[ev.title] ?? 0) + 1;
        return new Set(Object.keys(count).filter(t => count[t] > 2));
    }
    function isRoutine(ev) { return routineTitles.has(ev.title); }

    // Upcoming (including ongoing ones), up to `days` days
    function upcoming(limit, days) {
        const now = new Date(), horizon = new Date(now.getTime() + (days ?? 14) * 86400000);
        return visibleEvents.filter(ev => endOf(ev) > now && startOf(ev) < horizon)
            .sort((a, b) => startOf(a) - startOf(b)).slice(0, limit ?? 5);
    }

    // Calendar window (modules/calendar), on a given day
    function openWindow(day) { GlobalState.openCalendar(day ?? ""); }

    // refresh: besides Evolution's cache, ask it to query the server
    function sync(refresh) {
        if (syncProc.running) return;
        syncProc.command = ["python3", Paths.scripts + "/calendar/calendar_sync.py", "--dir", Paths.calendarDir, "sync", ...(refresh ? ["--refresh"] : [])];
        syncProc.running = true;
    }
    // New event; the script reads the calendar again after saving it, so `created` arrives before the process ends
    signal created
    signal createFailed(string message)
    readonly property bool saving: createProc.running && !createProc.answered
    function create(calendar, title, start, end, location) {
        if (createProc.running) { createFailed("Still saving the previous one, try again in a moment"); return; }
        createProc.answered = false;
        // --x=value: a title that starts with a dash isn't an option
        createProc.command = ["python3", Paths.scripts + "/calendar/calendar_sync.py", "--dir", Paths.calendarDir, "create", calendar,
            `--title=${title}`, `--start=${start}`, `--end=${end}`, `--location=${location}`];
        createProc.running = true;
    }
    Process {
        id: createProc
        property bool answered: false
        stdout: SplitParser {
            onRead: line => {
                let msg = {};
                try { msg = JSON.parse(line); } catch (e) { return; }
                if (msg.event === "created") { createProc.answered = true; root.created(); }
                else if (msg.event === "error") { createProc.answered = true; root.createFailed(msg.message); }
            }
        }
        onExited: { if (!answered) { answered = true; root.createFailed("Evolution didn't save it"); } root.reload(); }
    }
    function reload() { accountsFile.reload(); eventsFile.reload(); }
    // Other script commands (set-calendar …); accounts.json changes and the FileViews reload by themselves
    function run(args) {
        Quickshell.execDetached(["python3", Paths.scripts + "/calendar/calendar_sync.py", "--dir", Paths.calendarDir, ...args]);
    }

    FileView {
        id: accountsFile
        path: Paths.calendarDir + "/accounts.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.accounts = JSON.parse(text()).accounts ?? []; } catch (e) { console.warn("[CalendarEvents] accounts.json:", e); } }
        onLoadFailed: root.accounts = []
    }
    FileView {
        id: eventsFile
        path: Paths.calendarDir + "/events.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { const data = JSON.parse(text()); root.events = data.events ?? []; root.syncedAt = data.syncedAt ?? 0; }
            catch (e) { console.warn("[CalendarEvents] events.json:", e); }
        }
        onLoadFailed: root.events = []
    }
    Process {
        id: syncProc
        // FileView doesn't see files that didn't exist at startup (first account): reload when done
        onExited: root.reload()
        stderr: StdioCollector { onStreamFinished: if (text.trim()) console.warn("[CalendarEvents] sync:", text.trim()) }
    }

    // ---------- sync and notifications ----------
    // The shell sends the reminders: Evolution's are turned off, otherwise they arrive twice
    Component.onCompleted: if (owner) Quickshell.execDetached(["bash", "-c",
        "command -v gsettings >/dev/null || exit 0; s=org.gnome.evolution-data-server.calendar; " +
        "gsettings set $s notify-enable-display false 2>/dev/null; gsettings set $s notify-enable-audio false 2>/dev/null"])

    Timer {
        running: root.owner
        repeat: true
        triggeredOnStart: true
        interval: Math.max(5, root.options.syncMinutes) * 60000
        onTriggered: {
            root.sync(true);
            // Evolution starts it when opened and it stays alive (~300 MB) even with its reminders off
            Quickshell.execDetached(["pkill", "-x", "evolution-alarm"]);
        }
    }

    // uid + start of the ones already notified: if the event moves, it notifies again
    property var notified: ({})
    Timer {
        running: root.owner && root.options.notify && root.accounts.length > 0
        repeat: true
        triggeredOnStart: true
        interval: 30000
        onTriggered: {
            const now = Date.now(), lead = Math.max(0, root.options.notifyMinutes) * 60000;
            for (const ev of root.visibleEvents) {
                if (ev.allDay) continue;
                const start = root.startOf(ev).getTime(), key = `${ev.uid}@${ev.start}`;
                // -60 s: if the shell started right as the event began, still notify
                if (start - now > lead || start - now < -60000 || root.notified[key]) continue;
                root.notified[key] = true;
                const minutes = Math.max(0, Math.round((start - now) / 60000));
                const lines = [`${minutes === 0 ? "Now" : `In ${minutes} min`} · ${root.timeLabel(ev)}`];
                if (ev.location) lines.push(ev.location);
                lines.push(root.calendarOf(ev).name);
                const esc = t => String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
                Quickshell.execDetached(["bash", Paths.scripts + "/calendar/notify.sh", root.titleOf(ev), lines.map(esc).join("\n"),
                    ev.meetingUrl ?? "", root.isoDate(root.startOf(ev)), Quickshell.shellDir]);
            }
        }
    }

    IpcHandler {
        target: "calendarEvents"
        function reload(): void { root.reload(); }
        function sync(): void { root.sync(true); }
        function open(day: string): void { root.openWindow(day); }
    }
}
