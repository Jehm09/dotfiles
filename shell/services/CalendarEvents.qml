pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Eventos de los calendarios de Evolution (solo lectura). Las cuentas se agregan en Evolution;
// scripts/calendar/calendar_sync.py vuelca sus eventos a accounts.json y events.json. Este servicio
// los lee, resincroniza cada `calendar.syncMinutes` y avisa `calendar.notifyMinutes` antes de cada evento.
Singleton {
    id: root

    // Con ./dev alongside ii sigue sincronizando y avisando: no duplicar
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

    // "YYYY-MM-DD" → eventos del día (todo el día primero, luego por hora); los de varios días en cada uno
    readonly property var byDate: {
        const result = {};
        for (const ev of visibleEvents) {
            const start = startOf(ev), end = endOf(ev);
            const day = new Date(start.getFullYear(), start.getMonth(), start.getDate());
            // Fin exclusivo: un evento que termina a las 00:00 no ocupa el día siguiente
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

    function isoDate(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    // Los de todo el día vienen como "YYYY-MM-DD" (hora local); los demás en UTC con Z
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

    // Próximos (incluye los que están en curso), hasta `days` días
    function upcoming(limit, days) {
        const now = new Date(), horizon = new Date(now.getTime() + (days ?? 14) * 86400000);
        return visibleEvents.filter(ev => endOf(ev) > now && startOf(ev) < horizon)
            .sort((a, b) => startOf(a) - startOf(b)).slice(0, limit ?? 5);
    }

    // Ventana de calendario (modules/calendar), en un día dado
    function openWindow(day) { GlobalState.openCalendar(day ?? ""); }

    // refresh: además de la caché de Evolution, le pide que consulte al servidor
    function sync(refresh) {
        if (syncProc.running) return;
        syncProc.command = ["python3", Paths.scripts + "/calendar/calendar_sync.py", "--dir", Paths.calendarDir, "sync", ...(refresh ? ["--refresh"] : [])];
        syncProc.running = true;
    }
    function reload() { accountsFile.reload(); eventsFile.reload(); }
    // Otros comandos del script (set-calendar …); accounts.json cambia y los FileView lo releen solos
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
        // El FileView no ve archivos que no existían al arrancar (primera cuenta): releer al terminar
        onExited: root.reload()
        stderr: StdioCollector { onStreamFinished: if (text.trim()) console.warn("[CalendarEvents] sync:", text.trim()) }
    }

    // ---------- sincronización y avisos ----------
    // Los avisos los da el shell: se apagan los de Evolution, que si no llegan duplicados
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
            // Evolution lo lanza al abrirse y queda vivo (~300 MB) aunque sus avisos estén apagados
            Quickshell.execDetached(["pkill", "-x", "evolution-alarm"]);
        }
    }

    // uid + inicio de los ya avisados: si el evento se mueve, se vuelve a avisar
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
                // -60 s: si el shell arrancó justo al empezar el evento, igual avisa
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
