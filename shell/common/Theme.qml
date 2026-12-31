pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shell colors, shapes, typography and motion.
// The palette comes from matugen, so it follows the wallpaper.
Singleton {
    id: root

    // --- color ---
    readonly property color bg: palette.background
    readonly property color layer1: palette.surface_container
    readonly property color layer2: palette.surface_container_high
    readonly property color layer3: palette.surface_container_highest
    readonly property color layer4: Qt.lighter(palette.surface_container_highest, 1.25)
    readonly property color text: palette.on_surface
    readonly property color textHi: Qt.lighter(palette.on_surface, 1.12)
    readonly property color textDim: palette.on_surface_variant
    readonly property color outline: palette.outline
    readonly property color outlineDim: palette.outline_variant
    readonly property color line: Qt.rgba(text.r, text.g, text.b, 0.08)
    readonly property color primary: palette.primary
    readonly property color textOnPrimary: palette.on_primary
    readonly property color primaryContainer: palette.primary_container
    readonly property color textOnPrimaryContainer: palette.on_primary_container
    readonly property color tertiary: palette.tertiary
    readonly property color error: palette.error
    readonly property color textOnError: palette.on_error
    // Green and amber for states and graphs (the M3 palette lacks them): same lightness as `error`,
    // so they work in light and dark mode
    readonly property color ok: Qt.hsla(0.27, 0.5, error.hslLightness, 1)
    readonly property color warn: Qt.hsla(0.1, 0.65, error.hslLightness, 1)
    readonly property color secondary: palette.secondary
    readonly property color secondaryContainer: palette.secondary_container
    readonly property color textOnSecondaryContainer: palette.on_secondary_container

    // --- whole UI scale (Settings → Appearance → Scale) ---
    readonly property real scale: Math.max(0.75, Math.min(2, Config.options.appearance.scale))
    function s(n) { return Math.round(n * scale); }

    // --- forma: escritorio, ni Android ni Windows ---
    readonly property real rounding: ({ sharp: 0.3, desktop: 1, round: 1.7 })[Config.options.appearance.corners] ?? 1
    readonly property int radiusWindow: s(12 * rounding)
    readonly property int radiusCard: s(10 * rounding)
    readonly property int radiusControl: s(7 * rounding)
    readonly property int radiusSmall: s(5 * rounding)
    // Panel opacity (Settings → Appearance → Transparency)
    readonly property real panelOpacity: Math.max(0.5, Math.min(1, Config.options.appearance.opacity))

    // --- typography ---
    readonly property string font: Config.options.appearance.font || "Google Sans Flex"
    readonly property string fontMono: Config.options.appearance.fontMono || "JetBrainsMono Nerd Font"
    readonly property string fontIcon: "Material Symbols Rounded"
    readonly property int textSize: s(13)

    // --- motion (same curves as Hyprland) ---
    // The main curve comes from Settings → Animations; panel speed scales the durations
    readonly property list<real> curveDecel: [...Config.options.animations.curvePoints, 1, 1]
    readonly property list<real> curveAccel: [0.3, 0, 0.8, 0.15, 1, 1]     // emphasizedAccel
    readonly property list<real> curveStandard: [0.2, 0, 0, 1, 1, 1]
    // 100% = normal, 200% = twice as fast, 0 = no animation
    readonly property real motion: Config.options.animations.panelsSpeed <= 0 ? 0 : 100 / Math.max(25, Config.options.animations.panelsSpeed)
    // Settings → Animations → Reduce motion: panels just fade in, without moving
    readonly property bool reduceMotion: Config.options.animations.reduceMotion
    // Every animation of a panel goes through here (or the three below): a fixed number ignores the speed chosen in Settings.
    // Loops, live meters and the lock screen keep their own time
    function ms(n) { return Math.round(n * motion); }
    readonly property int durFast: Math.round(150 * motion)
    readonly property int durNormal: Math.round(280 * motion)
    readonly property int durSlow: Math.round(400 * motion)

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/user/generated/colors.json"
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: palette
            property string background: "#0a0a0d"
            property string surface_container: "#0f0f14"
            property string surface_container_high: "#14141a"
            property string surface_container_highest: "#191921"
            property string on_surface: "#a9b1d6"
            property string on_surface_variant: "#787c99"
            property string outline: "#565f89"
            property string outline_variant: "#202330"
            property string primary: "#7aa2f7"
            property string on_primary: "#050507"
            property string primary_container: "#2c3853"
            property string on_primary_container: "#92aae6"
            property string tertiary: "#7dcfff"
            property string error: "#f7768e"
            property string on_error: "#1a0a0e"
            property string secondary: "#bb9af7"
            property string secondary_container: "#2e2a45"
            property string on_secondary_container: "#b2a6e6"
        }
    }
}
