pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Rutas compartidas. config.json/states.json/holidays.json se comparten con el shell de end-4
// mientras dure la transición (los scripts de colores y de idle los leen ahí).
Singleton {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property string state: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"
    readonly property string cache: Quickshell.env("XDG_CACHE_HOME") || home + "/.cache"
    readonly property string config: Quickshell.env("XDG_CONFIG_HOME") || home + "/.config"
    readonly property string scripts: Quickshell.shellPath("scripts")
    // Imagen animada por defecto (escritorio y overlay) cuando no se eligió ninguna
    // AVIF: alfa real y 60 fps con la mitad del peso de un WebP (lo lee el plugin kimageformats/qt6-avif)
    readonly property string defaultGif: Quickshell.shellPath("assets/images/shigure.avif")
    // Binario de tools/shellctl (Rust); ./dev y ./session lo compilan si falta
    readonly property string shellctl: Quickshell.shellPath("tools/shellctl/target/release/shellctl")
    readonly property string hyprDir: Quickshell.env("SHELL_HYPR_DIR") || home + "/.config/hypr"
    readonly property string statesJson: state + "/quickshell/states.json"
    readonly property string holidaysJson: config + "/settings/quickshell/holidays.json"
    readonly property string iiConfigJson: config + "/settings/quickshell/config.json"
    readonly property string shellState: state + "/shell"
    // URI escapada como GLib (encodeURI deja ? y # sin escapar): su md5 es el nombre de la miniatura freedesktop
    function fileUrl(path: string): string { return "file://" + encodeURI(path).replace(/\?/g, "%3F").replace(/#/g, "%23"); }
    function thumbnail(path: string): string { return "file://" + cache + "/thumbnails/large/" + Qt.md5(fileUrl(path)) + ".png"; }
    // Eventos sincronizados desde Evolution (compartido con ii: calendar_sync.py escribe acá)
    readonly property string calendarDir: state + "/quickshell/user/calendar"
    // Árbol de Hyprland: el propio (hypr/config/, con ./session) o el de end-4 (~/.config/hypr, con ./dev).
    // Se mira qué carga hyprland.lua: la de end-4 también exporta SHELL_HYPR_DIR.
    FileView { id: hyprMain; path: root.hyprDir + "/hyprland.lua" }
    readonly property bool ownHypr: hyprMain.loaded && hyprMain.text().includes('require("config.keybinds")')
    readonly property string hyprOverrides: hyprDir + (ownHypr ? "/config/overrides.lua" : "/hyprland/shellOverrides/main.lua")
    readonly property string keybindsLua: hyprDir + (ownHypr ? "/config/keybinds.lua" : "/hyprland/keybinds.lua")
    // Atajos propios de end-4 (custom/); en el árbol propio están todos en keybindsLua
    readonly property string customKeybindsLua: ownHypr ? "" : hyprDir + "/custom/keybinds.lua"
}
