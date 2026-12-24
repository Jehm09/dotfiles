import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common
import qs.services

// Global shortcuts and IPC that don't belong to a specific panel. Same names as end-4's shell, so
// keybinds.lua doesn't change. It also forces the services that register their own shortcuts to exist
// (QML singletons only exist when something uses them).
Scope {
    id: root
    Component.onCompleted: {
        [RegionTools.active, Search.open, Media.player, Minimized.park, Toggles.gameMode, Osd.visible, HyprAnimations.file];
        applyWindowRules();
    }

    // Settings floats large and centered even if the running Hyprland lacks the rule (e.g. with ./dev).
    // A config reload (color change, saving a .lua) clears what eval applied: reapply it.
    // The shell's own windows: floating, centered and sized relative to the monitor (no size: their own,
    // e.g. the image viewer, which fits the image)
    readonly property var shellWindows: [["Shell Settings", 0.62, 0.8], ["Shell Calendar", 0.6, 0.72], ["Shell Image", 0, 0]]
    function applyWindowRules() {
        Quickshell.execDetached(["hyprctl", "eval", shellWindows.map(([title, w, h]) =>
            `hl.window_rule({ match = { title = "^(${title})$" }, float = true }) `
            + (w ? `hl.window_rule({ match = { title = "^(${title})$" }, size = { "(monitor_w*${w})", "(monitor_h*${h})" } }) ` : "")
            + `hl.window_rule({ match = { title = "^(${title})$" }, center = true })`).join(" ")]);
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) { if (event.name === "configreloaded") applyRulesLater.restart(); }
    }
    Timer { id: applyRulesLater; interval: 300; onTriggered: root.applyWindowRules() }

    IpcHandler {
        target: "shell"
        // keybinds.lua: "qs ... ipc call shell alive || <fallback without the shell>"
        function alive(): void {}
        function reload(): void { Quickshell.reload(true); }
    }
    // Super+I: open on another workspace or monitor → brings it to you; already here → focuses it; focused → closes it
    function toggleSettings() {
        const t = GlobalState.settingsOpen ? Hyprland.toplevels.values.find(w => w.title === "Shell Settings") : null;
        if (!t) { GlobalState.settingsOpen = !GlobalState.settingsOpen; return; }
        const here = Hyprland.focusedMonitor?.activeWorkspace;
        const win = `address:${t.address.startsWith("0x") ? t.address : "0x" + t.address}`;
        if (here && t.workspace?.id !== here.id) {
            Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${here.id}, follow = false, window = "${win}" })`);
            Hyprland.dispatch(`hl.dsp.focus({ window = "${win}" })`);
        } else if (!t.activated) Hyprland.dispatch(`hl.dsp.focus({ window = "${win}" })`);
        else GlobalState.settingsOpen = false;
    }
    IpcHandler {
        target: "settings"
        function toggle(): void { root.toggleSettings(); }
        function open(page: string): void { GlobalState.openSettings(page); }
        function close(): void { GlobalState.settingsOpen = false; }
    }
    IpcHandler {
        target: "bar"
        function toggle(): void { GlobalState.barVisible = !GlobalState.barVisible; }
    }
    IpcHandler {
        target: "media"
        function toggle(): void { GlobalState.mediaOpen = !GlobalState.mediaOpen; }
        function open(): void { GlobalState.mediaOpen = true; }
        function close(): void { GlobalState.mediaOpen = false; }
    }
    IpcHandler {
        target: "session"
        function toggle(): void { GlobalState.sessionOpen = !GlobalState.sessionOpen; }
        function open(): void { GlobalState.sessionOpen = true; }
        function close(): void { GlobalState.sessionOpen = false; }
    }

    GlobalShortcut { name: "barToggle"; description: "Toggle bar"; onPressed: GlobalState.barVisible = !GlobalState.barVisible }
    GlobalShortcut { name: "mediaControlsToggle"; description: "Toggle media controls"; onPressed: GlobalState.mediaOpen = !GlobalState.mediaOpen }
    GlobalShortcut { name: "sessionToggle"; description: "Toggle session menu"; onPressed: GlobalState.sessionOpen = !GlobalState.sessionOpen }
    GlobalShortcut { name: "toggleLightDark"; description: "Toggle light/dark mode"; onPressed: Toggles.toggleDarkMode() }
    GlobalShortcut { name: "cheatsheetToggle"; description: "Keybinds"; onPressed: GlobalState.openSettings("keybinds") }
    GlobalShortcut { name: "wallpaperSelectorToggle"; description: "Change wallpaper"; onPressed: GlobalState.wallpaperSelectorOpen = !GlobalState.wallpaperSelectorOpen }
    GlobalShortcut { name: "wallpaperSelectorRandom"; description: "Random wallpaper"; onPressed: Wallpapers.random() }
    // Super held: the bar shows the workspace numbers
    GlobalShortcut {
        name: "workspaceNumber"
        description: "Show workspace numbers while Super is held"
        onPressed: numberDelay.restart()
        onReleased: { numberDelay.stop(); GlobalState.superHeld = false; }
    }
    // 300 ms = peekTimer in hypr/config/keybinds.lua (that release doesn't open the launcher): change both together
    Timer { id: numberDelay; interval: 300; onTriggered: GlobalState.superHeld = true }

    // At startup this shell becomes the tray: Discord and other Electron apps don't register
    // again by themselves, so they're found and registered (tools/shellctl/src/tray.rs)
    Timer { interval: 3000; running: true; onTriggered: Quickshell.execDetached([Paths.shellctl, "tray", "rescan"]) }
    // Once a day: orphaned or excess thumbnails (200 MB cap) and old crash reports (tools/shellctl/src/cache.rs),
    // and exchange rates for the launcher calculator (qalc ships the ones from when the package was built).
    // A minute after startup and then every hour; each does nothing if it already ran in the last 24 h
    Timer {
        interval: 60000; running: true; repeat: true
        onTriggered: {
            interval = 3600000;
            Quickshell.execDetached([Paths.shellctl, "cache-clean", "--apply", "--daily"]);
            // qalc's rates.json is the marker; no stdin because qalc -e sometimes asks something
            Quickshell.execDetached(["sh", "-c", 'f="${XDG_DATA_HOME:-$HOME/.local/share}/qalculate/rates.json"; '
                + '[ -n "$(find "$f" -mmin -1440 2>/dev/null)" ] || qalc -e </dev/null >/dev/null 2>&1']);
        }
    }
}
