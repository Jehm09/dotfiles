pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared paths. config.json/states.json/holidays.json are shared with end-4's shell
// for now (the color and idle scripts read them there).
Singleton {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property string state: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"
    readonly property string cache: Quickshell.env("XDG_CACHE_HOME") || home + "/.cache"
    readonly property string config: Quickshell.env("XDG_CONFIG_HOME") || home + "/.config"
    readonly property string scripts: Quickshell.shellPath("scripts")
    // Default animated image (desktop and overlay) when none was picked
    // AVIF: real alpha and 60 fps at half the size of a WebP (read by the kimageformats/qt6-avif plugin)
    readonly property string defaultGif: Quickshell.shellPath("assets/images/shigure.avif")
    // tools/shellctl binary (Rust); ./dev and ./session build it if missing
    readonly property string shellctl: Quickshell.shellPath("tools/shellctl/target/release/shellctl")
    readonly property string hyprDir: Quickshell.env("SHELL_HYPR_DIR") || home + "/.config/hypr"
    readonly property string statesJson: state + "/quickshell/states.json"
    readonly property string holidaysJson: config + "/settings/quickshell/holidays.json"
    readonly property string iiConfigJson: config + "/settings/quickshell/config.json"
    readonly property string shellState: state + "/shell"
    // URI escaped like GLib (encodeURI leaves ? and # unescaped): its md5 is the freedesktop thumbnail name
    function fileUrl(path: string): string { return "file://" + encodeURI(path).replace(/\?/g, "%3F").replace(/#/g, "%23"); }
    function thumbnail(path: string): string { return "file://" + cache + "/thumbnails/large/" + Qt.md5(fileUrl(path)) + ".png"; }
    // Events synced from Evolution (shared with ii: calendar_sync.py writes here)
    readonly property string calendarDir: state + "/quickshell/user/calendar"
    // Hyprland tree: our own (hypr/config/, with ./session) or end-4's (~/.config/hypr, with ./dev).
    // Decided by what hyprland.lua loads: end-4's also exports SHELL_HYPR_DIR.
    FileView { id: hyprMain; path: root.hyprDir + "/hyprland.lua" }
    readonly property bool ownHypr: hyprMain.loaded && hyprMain.text().includes('require("config.keybinds")')
    readonly property string hyprOverrides: hyprDir + (ownHypr ? "/config/overrides.lua" : "/hyprland/shellOverrides/main.lua")
    readonly property string keybindsLua: hyprDir + (ownHypr ? "/config/keybinds.lua" : "/hyprland/keybinds.lua")
    // end-4's own keybinds (custom/); in our tree they're all in keybindsLua
    readonly property string customKeybindsLua: ownHypr ? "" : hyprDir + "/custom/keybinds.lua"
}
