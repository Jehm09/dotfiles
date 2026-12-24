pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Minimized windows: kept in a hidden special workspace and sent back where they were.
// Same global shortcut name as before, so Super+H stays the same.
Singleton {
    id: root
    readonly property string park: "special:minimized"
    property var origin: ({})   // address → workspace it came from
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
