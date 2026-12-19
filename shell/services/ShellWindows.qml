pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Ventanas propias del shell (Settings, Calendar): encontrarlas en Hyprland y traerlas al workspace
// actual si ya estaban abiertas en otro (como en end-4).
Singleton {
    function toplevel(title) { return Hyprland.toplevels.values.find(t => t.title === title) ?? null; }
    function addr(t) { return t.address.startsWith("0x") ? t.address : "0x" + t.address; }
    function raise(title) {
        const t = toplevel(title);
        const ws = Hyprland.focusedMonitor?.activeWorkspace?.id;
        if (!t) { Hyprland.dispatch(`hl.dsp.focus({ window = "title:^${title}$" })`); return; }
        if (ws !== undefined && t.workspace?.id !== ws)
            Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${ws}, follow = false, window = "address:${addr(t)}" })`);
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addr(t)}" })`);
    }
    function toggleMaximized(title) {
        const t = toplevel(title);
        if (t) Hyprland.dispatch(`hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = "address:${addr(t)}" })`);
    }
    function minimize(title) { const t = toplevel(title); if (t) Minimized.minimize(t); }
}
