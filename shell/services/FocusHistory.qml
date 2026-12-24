pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Window usage order (last focused first). Used to show only the main app of each
// workspace: the one used most recently there.
Singleton {
    id: root
    property list<string> order: []

    function rank(toplevel) {
        const i = order.indexOf(toplevel.address);
        if (i >= 0) return i;
        // Before it was focused this session: the order Hyprland gives at startup
        return 1000 + (toplevel.lastIpcObject?.focusHistoryID ?? 999);
    }

    // Main app of a workspace: the most recent one it has
    function mainOn(wsId) {
        const wins = Hyprland.toplevels.values.filter(t => t.workspace?.id === wsId);
        if (wins.length === 0) return null;
        return wins.reduce((best, t) => rank(t) < rank(best) ? t : best);
    }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() {
            const a = Hyprland.activeToplevel?.address;
            if (!a) return;
            root.order = [a, ...root.order.filter(x => x !== a)].slice(0, 200);
        }
    }

    Component.onCompleted: Hyprland.refreshToplevels()
}
