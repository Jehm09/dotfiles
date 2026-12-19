pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Orden de uso de las ventanas (la última enfocada primero). Sirve para mostrar en cada workspace
// solo su app principal: la que se usó más recientemente ahí.
Singleton {
    id: root
    property list<string> order: []

    function rank(toplevel) {
        const i = order.indexOf(toplevel.address);
        if (i >= 0) return i;
        // Antes de enfocarla en esta sesión: el orden que da Hyprland al arrancar
        return 1000 + (toplevel.lastIpcObject?.focusHistoryID ?? 999);
    }

    // App principal de un workspace: la más reciente de las que tiene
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
