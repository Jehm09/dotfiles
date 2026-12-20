pragma Singleton
import Quickshell
import Quickshell.Hyprland

// Acciones de sesión. Las de apagar/reiniciar cierran antes las ventanas con gracia (como ii).
// Bloquear va directo al shell; suspender bloquea antes de dormir (no depende de hypridle).
Singleton {
    function closeAllWindows() {
        for (const t of Hyprland.toplevels.values) {
            const pid = t.lastIpcObject?.pid;
            if (pid) Quickshell.execDetached(["kill", String(pid)]);
        }
    }
    function lock() { GlobalState.lockRequested(); }
    function suspend() { lock(); Quickshell.execDetached(["bash", "-c", "sleep 0.5; systemctl suspend || loginctl suspend"]); }
    function hibernate() { Quickshell.execDetached(["bash", "-c", "systemctl hibernate || loginctl hibernate"]); }
    function logout() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", "sleep 0.5; hyprctl dispatch 'hl.dsp.exit()' || pkill -i Hyprland"]); }
    function poweroff() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", "systemctl poweroff || loginctl poweroff"]); }
    function reboot() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", "systemctl reboot || loginctl reboot"]); }
    function rebootToFirmware() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", "systemctl reboot --firmware-setup || loginctl reboot --firmware-setup"]); }
}
