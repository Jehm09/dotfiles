pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Ventanas minimizadas: se guardan en un workspace especial oculto y vuelven a donde estaban.
// Mismo nombre de atajo global que el shell actual, así Super+H sigue igual.
Singleton {
    id: root
    readonly property string park: "special:minimized"
    property var origin: ({})   // dirección → workspace de donde salió
    readonly property var windows: Hyprland.toplevels.values.filter(t => t.workspace?.name === root.park)

    function minimize(toplevel) {
        if (!toplevel) return;
        const addr = toplevel.address.startsWith("0x") ? toplevel.address : "0x" + toplevel.address;
        origin[addr] = toplevel.workspace?.name ?? "1";
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${park}", follow = false, window = "address:${addr}" })`);
    }

    function restore(toplevel) {
        const addr = toplevel.address.startsWith("0x") ? toplevel.address : "0x" + toplevel.address;
        const target = origin[addr] ?? Hyprland.focusedWorkspace?.name ?? "1";
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = "${target}", follow = false, window = "address:${addr}" })`);
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addr}" })`);
        delete origin[addr];
    }

    GlobalShortcut {
        name: "minimizeFocused"
        description: "Minimize the focused window to the bar"
        onPressed: root.minimize(Hyprland.activeToplevel)
    }
}
