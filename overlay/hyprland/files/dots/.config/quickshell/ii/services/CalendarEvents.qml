pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * Eventos de los calendarios de Evolution (evolution-data-server), solo lectura. Las cuentas se agregan en
 * Evolution; scripts/calendar/calendar_sync.py vuelca sus eventos a accounts.json y events.json, que se
 * leen acá. Lo usan la barra, el sidebar, Settings y la ventana de calendario (procesos distintos):
 * la sincronización periódica y los avisos viven en CalendarNotifier, que solo corre en el shell.
 */
Singleton {
    id: root

    readonly property string script: `${Directories.scriptPath}/calendar/calendar_sync.py`
    readonly property string dir: Directories.calendarDir

    property var accounts: []
    property var events: []
    property real syncedAt: 0
    readonly property bool syncing: syncProc.running

    // "cuenta|calendario" -> { color, name, account, enabled }
    readonly property var calendars: {
        const result = {};
        for (const account of root.accounts) {
            for (const cal of account.calendars ?? []) {
                result[`${account.id}|${cal.id}`] = {
                    color: cal.color || cal.providerColor || Appearance.colors.colPrimary,
                    name: cal.name,
                    account: account.email,
                    enabled: cal.enabled
                };
            }
        }
        return result;
    }

    readonly property var visibleEvents: root.events.filter(ev => root.calendars[`${ev.account}|${ev.calendar}`]?.enabled)

    // "YYYY-MM-DD" -> eventos de ese día (todo el día primero, luego por hora). Un evento de varios días
    // aparece en cada uno.
    readonly property var byDate: {
        const result = {};
        for (const ev of root.visibleEvents) {
            const start = root.startOf(ev);
            const end = root.endOf(ev);
            const day = new Date(start.getFullYear(), start.getMonth(), start.getDate());
            // Fin exclusivo: un evento que termina a las 00:00 no ocupa el día siguiente.
            for (let i = 0; i < 62 && (day < end || i === 0); i++) {
                const key = root.isoDate(day);
                (result[key] = result[key] ?? []).push(ev);
                day.setDate(day.getDate() + 1);
            }
        }
        for (const key of Object.keys(result)) {
            result[key].sort((a, b) => (b.allDay - a.allDay) || (root.startOf(a) - root.startOf(b)));
        }
        return result;
    }

    function isoDate(date) {
        const pad = n => String(n).padStart(2, "0");
        return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
    }

    // Los de todo el día vienen como "YYYY-MM-DD" (hora local); los demás en UTC con Z.
    function parse(value, allDay) {
        if (!allDay) return new Date(value);
        const [y, m, d] = value.split("-").map(Number);
        return new Date(y, m - 1, d);
    }
    function startOf(ev) { return root.parse(ev.start, ev.allDay); }
    function endOf(ev) { return root.parse(ev.end, ev.allDay); }

    function eventsOn(isoDay) {
        return root.byDate[isoDay] ?? [];
    }

    function colorOf(ev) {
        return root.calendars[`${ev.account}|${ev.calendar}`]?.color ?? Appearance.colors.colPrimary;
    }

    function calendarOf(ev) {
        return root.calendars[`${ev.account}|${ev.calendar}`] ?? { name: "", account: "" };
    }

    function titleOf(ev) {
        return ev.title || Translation.tr("(No title)");
    }

    // Próximos eventos (incluye los que están en curso), hasta `days` días.
    function upcoming(limit, days) {
        const now = new Date();
        const horizon = new Date(now.getTime() + (days ?? 14) * 86400000);
        return root.visibleEvents
            .filter(ev => root.endOf(ev) > now && root.startOf(ev) < horizon)
            .sort((a, b) => root.startOf(a) - root.startOf(b))
            .slice(0, limit ?? 5);
    }

    function formatTime(date) {
        return Qt.locale().toString(date, Config.options?.time.format ?? "hh:mm");
    }

    function timeLabel(ev) {
        if (ev.allDay) return Translation.tr("All day");
        return `${root.formatTime(root.startOf(ev))} – ${root.formatTime(root.endOf(ev))}`;
    }

    // "Hoy", "Mañana" o la fecha corta, para listas de próximos eventos.
    function dayLabel(date) {
        const today = new Date();
        const startOfToday = new Date(today.getFullYear(), today.getMonth(), today.getDate());
        const diff = Math.round((new Date(date.getFullYear(), date.getMonth(), date.getDate()) - startOfToday) / 86400000);
        if (diff <= 0) return Translation.tr("Today");
        if (diff === 1) return Translation.tr("Tomorrow");
        return date.toLocaleDateString(Qt.locale(Config.options.calendar.locale), "ddd d MMM");
    }

    function escapeHtml(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    // calendar_sync.py vía run.sh, que al terminar avisa a todos los procesos (calendarEvents reload).
    function command(args) {
        return [...QsLaunch.cleanEnv, "bash", Quickshell.shellPath("scripts/calendar/run.sh"), Quickshell.shellPath(""), "--dir", root.dir, ...args];
    }

    function run(args) {
        Quickshell.execDetached(root.command(args));
    }

    // refresh: además de leer la caché de Evolution, le pide que consulte al servidor (red).
    function sync(refresh) {
        if (syncProc.running) return;
        syncProc.command = root.command(["sync", ...(refresh ? ["--refresh"] : [])]);
        syncProc.running = true;
    }

    function reload() {
        accountsFile.reload();
        eventsFile.reload();
    }

    FileView {
        id: accountsFile
        path: `${root.dir}/accounts.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.accounts = JSON.parse(text()).accounts ?? [];
            } catch (e) {
                console.warn("[CalendarEvents] accounts.json inválido:", e);
            }
        }
        onLoadFailed: root.accounts = []
    }

    FileView {
        id: eventsFile
        path: `${root.dir}/events.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.events = data.events ?? [];
                root.syncedAt = data.syncedAt ?? 0;
            } catch (e) {
                console.warn("[CalendarEvents] events.json inválido:", e);
            }
        }
        onLoadFailed: root.events = []
    }

    IpcHandler {
        target: "calendarEvents"

        function reload(): void {
            root.reload();
        }
    }

    Process {
        id: syncProc
        stderr: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) console.warn("[CalendarEvents] sync:", text.trim())
        }
    }
}
