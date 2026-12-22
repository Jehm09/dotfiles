pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.common

// Servidor de notificaciones: historial (lo que queda en el sidebar) y popups (lo que se ve un
// rato en pantalla). En modo "alongside" no se registra: ese servidor lo tiene el shell actual.
Singleton {
    id: root
    readonly property bool enabled: Quickshell.env("SHELL_DEV_ALONGSIDE") !== "1"
    readonly property var list: loader.item ? [...loader.item.trackedNotifications.values].reverse() : []
    readonly property int count: list.length
    property list<var> popups: []           // notificaciones visibles como popup
    property var arrived: ({})               // id → Date de llegada
    property var expiry: ({})                // id → epoch ms en que el popup se va solo (las críticas no tienen)
    property bool paused: false              // mouse sobre los popups: no se van

    function clearAll() { for (const n of [...list]) n.dismiss(); }
    // Popups a la vez (Settings → Notifications): con el máximo, la más vieja sale por abajo de la pila ("overflow")
    readonly property int maxPopups: Math.max(1, Math.min(5, Config.options.notifications.maxPopups ?? 5))
    onMaxPopupsChanged: trimPopups()
    function trimPopups() { for (const p of popups.filter(p => p && !leaving[p.id]).slice(maxPopups)) hidePopup(p, "overflow"); }
    // Quitar un popup: primero se marca y el popup se va animado (NotificationPopups); al terminar llama a dropPopup
    property var leaving: ({})               // id → true (se venció o se cerró) | "overflow" (la empujó una nueva)
    function hidePopup(n, how) {
        if (!n || leaving[n.id] || !popups.includes(n)) return;
        leaving = Object.assign({}, leaving, { [n.id]: how ?? true });
    }
    function dropPopup(n) {
        popups = popups.filter(p => p && p !== n);
        if (n) { const l = Object.assign({}, leaving); delete l[n.id]; leaving = l; }
    }

    // Cuánto dura un popup: lo que pida la app si es razonable; si no, el valor de Settings
    // (las de baja prioridad, un poco menos). Las críticas se quedan hasta cerrarlas.
    function timeoutFor(n) {
        const base = Config.options.notifications.timeout;
        if (n.expireTimeout > 0) return Math.min(n.expireTimeout, base * 2);
        return n.urgency === NotificationUrgency.Low ? Math.round(base * 0.7) : base;
    }
    onPopupsChanged: if (popups.length === 0) paused = false
    onPausedChanged: {
        // Al sacar el mouse, a cada popup le quedan al menos 2 s
        if (paused) return;
        const now = Date.now(), e = Object.assign({}, expiry);
        for (const id in e) e[id] = Math.max(e[id], now + 2000);
        expiry = e;
    }
    Timer {
        running: root.popups.length > 0 && !root.paused
        interval: 250
        repeat: true
        onTriggered: {
            const now = Date.now();
            for (const n of root.popups) if (n && root.expiry[n.id] && root.expiry[n.id] <= now) root.hidePopup(n);
        }
    }

    // ---------- por app (Settings → Notifications) ----------
    readonly property var cfg: Config.options.notifications
    // Apps que ya suenan solas: el shell no suma el suyo (vienen en "None")
    readonly property var ownSoundApps: ["discord", "vesktop", "webcord", "slack", "telegram", "signal", "whatsapp", "zapzap", "teams", "thunderbird", "element"]
    // Cada app que mandó algo: clave → { name, icon, desktop, last, recent (ms de la última semana), quiet (pidió no sonar) }
    readonly property var apps: appsFile.apps
    readonly property var appKeys: Object.keys(apps).sort((a, b) => apps[b].last - apps[a].last)
    function appKey(n) { return (n.desktopEntry || n.appName || "unknown").toLowerCase(); }
    // Nombre para mostrar: el de su .desktop si se encuentra ("Discord" en vez de "discord")
    function appName(key) {
        const a = apps[key] ?? {};
        for (const id of [a.desktop, a.name]) { const n = id ? AppIcons.nameFor(id) : ""; if (n && n !== id) return n; }
        return a.name || key;
    }
    function playsOwn(key) {
        const name = (apps[key]?.name ?? "").toLowerCase();
        return !!apps[key]?.quiet || ownSoundApps.some(o => key.includes(o) || name.includes(o));
    }
    function appSettings(key) { return Object.assign({ popups: true, sound: playsOwn(key) ? "none" : "shell", dnd: false }, cfg.apps[key] ?? {}); }
    function setApp(key, field, value) {
        const all = Object.assign({}, cfg.apps);
        all[key] = Object.assign({}, all[key] ?? {}, { [field]: value });
        cfg.apps = all;
    }
    function clearApp(key) { for (const n of [...list]) if (appKey(n) === key) n.dismiss(); }
    function record(n, key) {
        const now = Date.now(), all = Object.assign({}, apps), prev = all[key] ?? {};
        all[key] = {
            name: n.appName || prev.name || key, icon: n.appIcon || prev.icon || "", desktop: n.desktopEntry || prev.desktop || "",
            last: now, recent: [...(prev.recent ?? []).filter(t => t >= now - 7 * 86400000), now].slice(-300),
            quiet: !!prev.quiet || !!n.hints?.["suppress-sound"]
        };
        appsFile.apps = all;
    }
    FileView {
        path: Paths.shellState + "/notifications.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter { id: appsFile; property var apps: ({}) }
    }

    // Qué suena (mockup 23·B): el aviso del shell con su propio evento (USB), nada si la app suena sola o pidió
    // silencio, y si no el de urgente, alarma, el que trae la notificación o el de notificación
    function playSound(n, app, urgent, alarm) {
        const h = n.hints ?? {};
        const event = h["x-shell-event"] ?? "";
        if (event) { SystemSounds.play(event.replace(/-off$/, ""), event.endsWith("-off")); return; }
        if (app.sound !== "shell" || h["suppress-sound"]) return;
        if (urgent) { SystemSounds.play("urgent"); return; }
        if (alarm) { SystemSounds.play("alarm"); return; }
        if (!SystemSounds.cfg.enabled || !SystemSounds.cfg.events.notification) return;
        if (h["sound-file"]) SystemSounds.playFile(String(h["sound-file"]).replace(/^file:\/\//, ""));
        else if (h["sound-name"]) SystemSounds.playNames([h["sound-name"], ...SystemSounds.events[0].names], n.appName);
        else SystemSounds.play("notification");
    }

    function timeAgo(n, now) {
        const t = n ? arrived[n.id] : 0;
        if (!t) return "";
        const m = Math.floor((now - t) / 60000);
        return m < 1 ? "now" : m < 60 ? `${m}m` : m < 1440 ? `${Math.floor(m / 60)}h` : `${Math.floor(m / 1440)}d`;
    }

    LazyLoader {
        id: loader
        active: root.enabled
        NotificationServer {
            keepOnReload: true
            bodySupported: true
            bodyMarkupSupported: true
            imageSupported: true
            actionsSupported: true
            persistenceSupported: true
            onNotification: n => {
                n.tracked = true;
                root.arrived[n.id] = new Date();
                const key = root.appKey(n);
                root.record(n, key);
                // Siempre queda en la lista del sidebar. Popup: si la app los muestra y, con No molestar, si es
                // urgente, una alarma o una app permitida (según "During Do not disturb, still show")
                const app = root.appSettings(key);
                const urgent = n.urgency === NotificationUrgency.Critical;
                const alarm = /alarm/i.test(n.hints?.category ?? "");
                const dnd = GlobalState.doNotDisturb, allow = root.cfg.dndAllow;
                const passes = urgent || (alarm && allow !== "urgent") || (app.dnd && allow === "apps");
                const shows = app.popups && (!dnd || passes);
                if (shows && !GlobalState.sidebarOpen) {
                    if (!urgent) root.expiry[n.id] = Date.now() + root.timeoutFor(n);
                    root.popups = [n, ...root.popups];
                    root.trimPopups();
                }
                if (shows && (!dnd || urgent || alarm || root.cfg.dndSound)) root.playSound(n, app, urgent, alarm);
                n.closed.connect(() => root.hidePopup(n));
            }
        }
    }
}
