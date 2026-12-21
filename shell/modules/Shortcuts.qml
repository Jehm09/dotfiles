import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common
import qs.services

// Atajos globales e IPC que no son de un panel concreto. Mismos nombres que el shell de end-4, así
// keybinds.lua no cambia. Además fuerza a crear los servicios que registran sus propios atajos
// (los singletons de QML solo existen cuando algo los usa).
Scope {
    id: root
    Component.onCompleted: {
        [RegionTools.active, Search.open, Media.player, Minimized.park, Toggles.gameMode, Osd.visible, HyprAnimations.file];
        applyWindowRules();
    }

    // Settings flota grande y centrada aunque el Hyprland en uso no traiga la regla (p. ej. con ./dev).
    // Una recarga de config (cambio de colores, guardar un .lua) borra lo aplicado con eval: se reaplica.
    // Ventanas propias del shell: flotantes, centradas y con tamaño relativo al monitor (sin tamaño: el suyo,
    // p. ej. el visor de imágenes, que se ajusta a la imagen)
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
        // keybinds.lua: "qs ... ipc call shell alive || <alternativa sin shell>"
        function alive(): void {}
        function reload(): void { Quickshell.reload(true); }
    }
    // Super+I: abierta en otro workspace o monitor → la trae a donde estás; ya ahí → la enfoca; enfocada → la cierra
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
    // Super mantenido: la barra muestra los números de los workspaces
    GlobalShortcut {
        name: "workspaceNumber"
        description: "Show workspace numbers while Super is held"
        onPressed: numberDelay.restart()
        onReleased: { numberDelay.stop(); GlobalState.superHeld = false; }
    }
    // 300 ms = peekTimer de hypr/config/keybinds.lua (ese soltar no abre el launcher): cambiar los dos juntos
    Timer { id: numberDelay; interval: 300; onTriggered: GlobalState.superHeld = true }

    // Al arrancar este shell pasa a ser el tray: Discord y otras apps de Electron no se vuelven a
    // registrar solas, así que se buscan y se registran (tools/shellctl/src/tray.rs)
    Timer { interval: 3000; running: true; onTriggered: Quickshell.execDetached([Paths.shellctl, "tray", "rescan"]) }
    // Una vez al día: miniaturas huérfanas o de más (tope 200 MB) y reportes de fallos viejos (tools/shellctl/src/cache.rs),
    // y tasas de cambio de la calculadora del launcher (qalc trae las de cuando se armó el paquete).
    // Al minuto de arrancar y después cada hora; cada uno no hace nada si ya corrió en las últimas 24 h
    Timer {
        interval: 60000; running: true; repeat: true
        onTriggered: {
            interval = 3600000;
            Quickshell.execDetached([Paths.shellctl, "cache-clean", "--apply", "--daily"]);
            // rates.json de qalc hace de marca; sin entrada porque qalc -e a veces pregunta algo
            Quickshell.execDetached(["sh", "-c", 'f="${XDG_DATA_HOME:-$HOME/.local/share}/qalculate/rates.json"; '
                + '[ -n "$(find "$f" -mmin -1440 2>/dev/null)" ] || qalc -e </dev/null >/dev/null 2>&1']);
        }
    }
}
