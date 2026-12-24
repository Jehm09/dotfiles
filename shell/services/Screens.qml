pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Main monitor: the first in Display → Order (by EDID description, like the display scripts);
// without an order, the first one Quickshell reports. Everything tolerates an empty list (reloads).
Singleton {
    id: root
    // Direct binding and `var`: on config reload the old engine re-evaluates it half torn down and a
    // function typed `: string` left "Unable to assign [undefined] to QString" in the log.
    readonly property var mainName: {
        const screens = Quickshell.screens ?? [];
        const monitors = Hyprland.monitors?.values ?? [];
        for (const desc of Array.from(IiConfig.displayOrder ?? [])) {
            const m = monitors.find(m => m.lastIpcObject?.description === desc);
            if (m?.name && screens.some(s => s.name === m.name)) return m.name;
        }
        return screens[0]?.name ?? "";
    }
    // `var`, not ShellScreen: on reload the old engine re-evaluates them half torn down and gave undefined
    readonly property var main: Quickshell.screens.find(s => s.name === mainName) ?? Quickshell.screens[0] ?? null
    readonly property var focused: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? main
    // Monitors (lastIpcObject) in Display → Order: 1 is the main one. Settings (Home) and the share picker
    // number them that way even when drawn as they sit on the desktop
    readonly property var ordered: {
        const all = (Hyprland.monitors?.values ?? []).map(m => m.lastIpcObject).filter(m => m && m.width);
        const order = Array.from(IiConfig.displayOrder ?? []);
        const rank = m => { const i = order.indexOf(m.description); return i < 0 ? order.length + m.x / 1e5 : i; };
        return all.sort((a, b) => rank(a) - rank(b));
    }
    // Compared by name: lastIpcObject gives a new object on every read (indexOf gave -1 → "0")
    function numberOf(name) { return ordered.findIndex(m => m.name === name) + 1; }

    Component.onCompleted: Hyprland.refreshMonitors()
}
