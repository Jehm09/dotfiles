pragma Singleton
import QtQuick
import Quickshell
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
    // Quitar un popup: primero se marca y el popup se va animado (NotificationPopups); al terminar llama a dropPopup
    property var leaving: ({})               // id → true mientras sale
    function hidePopup(n) {
        if (!n || leaving[n.id] || !popups.includes(n)) return;
        leaving = Object.assign({}, leaving, { [n.id]: true });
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
                const showPopup = !GlobalState.sidebarOpen
                    && (!GlobalState.doNotDisturb || n.urgency === NotificationUrgency.Critical);
                if (showPopup) {
                    if (n.urgency !== NotificationUrgency.Critical) root.expiry[n.id] = Date.now() + root.timeoutFor(n);
                    root.popups = [n, ...root.popups].slice(0, 5);
                }
                n.closed.connect(() => root.hidePopup(n));
            }
        }
    }
}
