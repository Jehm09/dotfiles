pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Monitor principal: el primero de Display → Orden (por descripción EDID, igual que los scripts de
// pantallas); si no hay orden, el primero que reporte Quickshell. Todo tolera la lista vacía (recargas).
Singleton {
    id: root
    // Binding directo y `var`: al recargar la config el motor viejo la reevalúa a medio desarmar y una
    // función tipada `: string` dejaba "Unable to assign [undefined] to QString" en el log.
    readonly property var mainName: {
        const screens = Quickshell.screens ?? [];
        const monitors = Hyprland.monitors?.values ?? [];
        for (const desc of Array.from(IiConfig.displayOrder ?? [])) {
            const m = monitors.find(m => m.lastIpcObject?.description === desc);
            if (m?.name && screens.some(s => s.name === m.name)) return m.name;
        }
        return screens[0]?.name ?? "";
    }
    // `var`, no ShellScreen: al recargar, el motor viejo las reevalúa a medio desarmar y daba undefined
    readonly property var main: Quickshell.screens.find(s => s.name === mainName) ?? Quickshell.screens[0] ?? null
    readonly property var focused: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? main
    // Monitores (lastIpcObject) en el orden de Display → Orden: el 1 es el principal. Settings (Home) y el selector
    // para compartir los numeran así aunque los dibujen como están en el escritorio
    readonly property var ordered: {
        const all = (Hyprland.monitors?.values ?? []).map(m => m.lastIpcObject).filter(m => m && m.width);
        const order = Array.from(IiConfig.displayOrder ?? []);
        const rank = m => { const i = order.indexOf(m.description); return i < 0 ? order.length + m.x / 1e5 : i; };
        return all.sort((a, b) => rank(a) - rank(b));
    }
    // Se compara por nombre: lastIpcObject da un objeto nuevo en cada lectura (indexOf daba -1 → "0")
    function numberOf(name) { return ordered.findIndex(m => m.name === name) + 1; }

    Component.onCompleted: Hyprland.refreshMonitors()
}
