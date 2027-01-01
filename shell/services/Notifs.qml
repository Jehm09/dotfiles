pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.common

// Notification server: history (what stays in the sidebar) and popups (what shows on screen for
// a while). In "alongside" mode it doesn't register: the running shell owns that server.
Singleton {
    id: root
    readonly property bool enabled: Quickshell.env("SHELL_DEV_ALONGSIDE") !== "1"
    readonly property var list: loader.item ? [...loader.item.trackedNotifications.values].reverse() : []
    readonly property int count: list.length
    // Arrived since the controls were last open: what the bell highlights. The rest stay in the list, already seen
    readonly property int unread: list.filter(n => n && seen.unread.includes(`,${n.id},`)).length
    PersistentProperties { id: seen; reloadableId: "notifications-unread"; property string unread: "" }      // ",id,,id,": an object doesn't survive a reload
    Connections { target: GlobalState; function onPanelChanged() { if (GlobalState.panel === "controls") seen.unread = ""; } }
    property list<var> popups: []           // notifications visible as popups
    property var arrived: ({})               // id → arrival Date
    property var expiry: ({})                // id → epoch ms when the popup leaves by itself (critical ones have none)
    property bool paused: false              // mouse over the popups: they don't leave

    // Safe while a list is updating (a row on its way out): they go on the next turn of the event loop
    property var pending: []
    function dismissSoon(items) { pending = [...pending, ...items]; Qt.callLater(dismissPending); }
    function dismissPending() { const items = pending; pending = []; for (const n of items) n?.dismiss(); }
    function clearAll() { for (const n of [...list]) n.dismiss(); }
    // Popups at once (Settings → Notifications): at the max, the oldest leaves from the bottom of the stack ("overflow")
    readonly property int maxPopups: Math.max(1, Math.min(5, Config.options.notifications.maxPopups ?? 5))
    onMaxPopupsChanged: trimPopups()
    function trimPopups() { for (const p of popups.filter(p => p && !leaving[p.id]).slice(maxPopups)) hidePopup(p, "overflow"); }
    // Removing a popup: it's marked first and leaves animated (NotificationPopups); when done it calls dropPopup
    property var leaving: ({})               // id → true (expired or closed) | "overflow" (pushed out by a new one)
    function hidePopup(n, how) {
        if (!n || leaving[n.id] || !popups.includes(n)) return;
        leaving = Object.assign({}, leaving, { [n.id]: how ?? true });
    }
    function dropPopup(n) {
        popups = popups.filter(p => p && p !== n);
        if (n) { const l = Object.assign({}, leaving); delete l[n.id]; leaving = l; }
    }

    // How long a popup lasts: what the app asks if reasonable; otherwise the Settings value
    // (a bit less for low priority). Critical ones stay until closed.
    function timeoutFor(n) {
        const base = Config.options.notifications.timeout;
        if (n.expireTimeout > 0) return Math.min(n.expireTimeout, base * 2);
        return n.urgency === NotificationUrgency.Low ? Math.round(base * 0.7) : base;
    }
    onPopupsChanged: if (popups.length === 0) paused = false
    onPausedChanged: {
        // When the mouse leaves, each popup gets at least 2 s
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

    // ---------- per app (Settings → Notifications) ----------
    readonly property var cfg: Config.options.notifications
    // Apps that already make their own sound: the shell doesn't add its own (they come as "None")
    readonly property var ownSoundApps: ["discord", "vesktop", "webcord", "slack", "telegram", "signal", "whatsapp", "zapzap", "teams", "thunderbird", "element"]
    // Every app that sent something: key → { name, icon, desktop, last, recent (ms in the last week), quiet (asked for silence) }
    readonly property var apps: appsFile.apps
    readonly property var appKeys: Object.keys(apps).sort((a, b) => apps[b].last - apps[a].last)
    function appKey(n) { return (n.desktopEntry || n.appName || "unknown").toLowerCase(); }
    // Display name: the one in its .desktop if found ("Discord" instead of "discord")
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

    // What sounds: the shell's notice with its own event (USB), nothing if the app makes its own sound or asked
    // for silence, otherwise urgent, alarm, the one the notification carries, or the notification one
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
                if (!n.lastGeneration && GlobalState.panel !== "controls") seen.unread += `,${n.id},`;
                const key = root.appKey(n);
                root.record(n, key);
                // It always stays in the list. Popup: if the app shows them and, with Do not disturb, if it's
                // urgent, an alarm or an allowed app (per "During Do not disturb, still show")
                const app = root.appSettings(key);
                const urgent = n.urgency === NotificationUrgency.Critical;
                const alarm = /alarm/i.test(n.hints?.category ?? "");
                const dnd = GlobalState.doNotDisturb, allow = root.cfg.dndAllow;
                const passes = urgent || (alarm && allow !== "urgent") || (app.dnd && allow === "apps");
                const shows = app.popups && (!dnd || passes);
                if (shows && GlobalState.panel !== "controls") {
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
