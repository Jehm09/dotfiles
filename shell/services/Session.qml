pragma Singleton
import Quickshell
import Quickshell.Hyprland

// Session actions. Power off/reboot close windows gracefully first.
// Lock goes straight to the shell; suspend locks before sleeping (doesn't depend on hypridle).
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
    // Screens that start off and were connected in Settings → Display (the TV): turned off before logging out.
    // If still connected, the NVIDIA driver hangs ~3 s per screen when the compositor lets go
    readonly property string screensOff: "systemctl is-active -q shell-outputs.service && systemctl stop shell-outputs.service; "
    function logout() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", screensOff + "sleep 0.5; hyprctl dispatch 'hl.dsp.exit()' || pkill -i Hyprland"]); }
    function poweroff() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", screensOff + "systemctl poweroff || loginctl poweroff"]); }
    function reboot() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", screensOff + "systemctl reboot || loginctl reboot"]); }
    function rebootToFirmware() { closeAllWindows(); Quickshell.execDetached(["bash", "-c", screensOff + "systemctl reboot --firmware-setup || loginctl reboot --firmware-setup"]); }
}
