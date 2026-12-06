import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Solo en el shell (no en Settings ni en la ventana de calendario): relee Evolution cada
 * calendar.events.syncMinutes y avisa calendar.events.notifyMinutes antes de cada evento con hora.
 */
Scope {
    id: root

    readonly property var options: Config.options.calendar.events
    readonly property bool hasAccounts: CalendarEvents.accounts.length > 0
    // uid + inicio de los ya avisados: si el evento se mueve, se vuelve a avisar.
    property var notified: ({})

    function checkUpcoming() {
        if (!root.options.notify) return;
        const now = Date.now();
        const lead = Math.max(0, root.options.notifyMinutes) * 60000;
        for (const ev of CalendarEvents.visibleEvents) {
            if (ev.allDay) continue;
            const start = CalendarEvents.startOf(ev).getTime();
            const key = `${ev.uid}@${ev.start}`;
            // -60 s: si el shell arrancó justo al empezar el evento, igual avisa.
            if (start - now > lead || start - now < -60000 || root.notified[key]) continue;
            root.notified[key] = true;
            root.notify(ev, Math.max(0, Math.round((start - now) / 60000)));
        }
    }

    function notify(ev, minutes) {
        const cal = CalendarEvents.calendarOf(ev);
        const when = minutes === 0 ? Translation.tr("Now") : Translation.tr("In %1 min").arg(minutes);
        const lines = [`${when} · ${CalendarEvents.timeLabel(ev)}`];
        if (ev.location) lines.push(ev.location);
        lines.push(cal.name);
        Quickshell.execDetached([...QsLaunch.cleanEnv, "bash", `${Directories.scriptPath}/calendar/notify.sh`,
            CalendarEvents.titleOf(ev), lines.map(CalendarEvents.escapeHtml).join("\n"), ev.meetingUrl ?? "",
            CalendarEvents.isoDate(CalendarEvents.startOf(ev)), Quickshell.shellPath("calendar.qml")]);
    }

    // Los avisos los da el shell: se apagan los recordatorios propios de Evolution (evolution-alarm-notify),
    // que si no llegaban duplicados. Se reaplica en cada arranque por si es una instalación nueva.
    Component.onCompleted: Quickshell.execDetached(["bash", "-c",
        "command -v gsettings >/dev/null || exit 0; s=org.gnome.evolution-data-server.calendar; " +
        "gsettings set $s notify-enable-display false 2>/dev/null; gsettings set $s notify-enable-audio false 2>/dev/null"])

    // Corre aunque no haya cuentas todavía: así aparecen las que se agreguen en Evolution.
    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: Math.max(5, root.options.syncMinutes) * 60000
        onTriggered: {
            CalendarEvents.sync(true);
            // Evolution lo lanza al abrirse y queda vivo (~300 MB) aunque sus avisos estén apagados.
            Quickshell.execDetached(["pkill", "-x", "evolution-alarm"]);
        }
    }

    Timer {
        running: root.hasAccounts && root.options.notify
        repeat: true
        triggeredOnStart: true
        interval: 30000
        onTriggered: root.checkUpcoming()
    }

    IpcHandler {
        target: "calendar"

        function sync(): void {
            CalendarEvents.sync(true);
        }

        function open(day: string): void {
            QsLaunch.openCalendar(day);
        }
    }
}
