pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Monitor principal: el primero de Display → Orden (por descripción EDID, igual que los scripts de
// pantallas); si no hay orden, el primero que reporte Quickshell.
Singleton {
    id: root
    readonly property string mainName: findMain() ?? ""
    function findMain() {
        const order = IiConfig.displayOrder ?? [];
        const monitors = Hyprland.monitors.values;
        for (const desc of order) {
            const m = monitors.find(m => m.lastIpcObject?.description === desc);
            if (m && Quickshell.screens.some(s => s.name === m.name)) return m.name;
        }
        return Quickshell.screens[0]?.name ?? "";
    }
    readonly property ShellScreen main: Quickshell.screens.find(s => s.name === mainName) ?? Quickshell.screens[0]
    readonly property ShellScreen focused: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? main

    Component.onCompleted: Hyprland.refreshMonitors()
}
