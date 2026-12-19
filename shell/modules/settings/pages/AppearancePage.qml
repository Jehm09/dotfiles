pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Apariencia: de dónde salen los colores, forma (esquinas, transparencia) y tipografía.
// La lista completa de temas está en Themes; acá solo los más usados.
Page {
    id: page
    title: "Appearance"
    description: "Colors from your wallpaper, shape and type."
    readonly property var ap: Config.options.appearance
    readonly property var palette: IiConfig.palette
    readonly property bool themeSource: palette.source === "theme"

    // Los últimos 5 temas usados; si todavía son menos, se completa con los elegidos y algunos conocidos
    readonly property var quickThemes: {
        const ids = [...ap.recentThemes, palette.theme?.dark, palette.theme?.light, "tokyonight-dark", "catppuccin-mocha", "gruvbox-dark", "nord-nord"];
        const seen = new Set();
        return ids.map(id => IiConfig.themes.find(t => t.id === id)).filter(t => t && !seen.has(t.id) && seen.add(t.id)).slice(0, 5);
    }
    function isActive(t) { return themeSource && (t.mode === "dark" ? palette.theme?.dark : palette.theme?.light) === t.id && Toggles.darkMode === (t.mode === "dark"); }

    readonly property var families: Qt.fontFamilies()
    readonly property var uiFonts: families.filter(f => !/Nerd|Symbols|Emoji|Mono|Code|Icons|Material|Math|Braille/i.test(f)).map(f => ({ value: f, label: f, font: f }))
    readonly property var monoFonts: families.filter(f => /Mono|Code/i.test(f) && !/Propo/i.test(f)).map(f => ({ value: f, label: f, font: f }))

    Section {
        icon: "palette"; title: "Color"
        Flow {
            width: parent.width
            topPadding: Theme.s(14); bottomPadding: Theme.s(12)
            spacing: Theme.s(10)

            // Colores del fondo
            ColorCard {
                label: "From wallpaper"
                selected: !page.themeSource
                colors: [Theme.primary, Theme.secondary, Theme.tertiary]
                onPicked: IiConfig.useWallpaperColors()
                ClippingRectangle {
                    anchors.fill: parent; radius: Theme.radiusControl; color: "transparent"
                    Image { anchors.fill: parent; source: IiConfig.wallpaperThumb; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: Theme.s(260); opacity: 0.85 }
                }
            }
            Repeater {
                model: page.quickThemes
                delegate: ColorCard {
                    required property var modelData
                    label: modelData.name
                    selected: page.isActive(modelData)
                    background: modelData.bg
                    colors: [modelData.primary, modelData.secondary, modelData.tertiary]
                    onPicked: IiConfig.useTheme(modelData)
                }
            }
            ColorCard {
                label: "All themes…"
                background: Theme.layer2
                onPicked: GlobalState.openSettings("themes")
                Icon { anchors.centerIn: parent; text: "format_paint"; size: Theme.s(26); color: Theme.primary }
            }
        }
        SettingRow {
            label: "Dark mode"
            Segmented {
                options: [{ value: true, label: "Dark", icon: "dark_mode" }, { value: false, label: "Light", icon: "light_mode" }]
                value: Toggles.darkMode
                onPicked: v => { if (v !== Toggles.darkMode) Toggles.toggleDarkMode(); }
            }
        }
        SettingRow {
            label: "Automatic"
            description: `Light from ${Toggles.lightFrom}, dark from ${Toggles.darkFrom}` + (Weather.sunrise ? " (sunrise and sunset)" : "")
                + ". Switching by hand lasts until the next change."
            Switch { checked: page.ap.autoMode; onToggled: page.ap.autoMode = !page.ap.autoMode }
        }
        SettingRow {
            label: "Scheme"
            description: page.themeSource ? "Only for colors from the wallpaper" : "How strongly the accent tints surfaces"
            Segmented {
                enabled: !page.themeSource; opacity: enabled ? 1 : 0.45
                readonly property string current: page.palette?.type ?? "auto"
                options: [
                    { value: "auto", label: "Auto" },
                    { value: "scheme-neutral", label: "Neutral" },
                    { value: "scheme-tonal-spot", label: "Tonal" },
                    { value: "scheme-vibrant", label: "Vibrant" },
                    { value: "scheme-expressive", label: "Expressive" },
                    { value: "scheme-monochrome", label: "Mono" }
                ]
                value: current
                onPicked: v => IiConfig.write(".appearance.palette.type", v, IiConfig.switchwall)
            }
        }
    }

    Section {
        icon: "rounded_corner"; title: "Shape"
        SettingRow {
            divider: false
            label: "Corner radius"; description: "Panels, menus and controls of the shell"
            Row {
                spacing: Theme.s(8)
                Repeater {
                    model: [{ value: "sharp", label: "Sharp", r: 1 }, { value: "desktop", label: "Desktop", r: 6 }, { value: "round", label: "Round", r: 13 }]
                    delegate: Rectangle {
                        id: rc
                        required property var modelData
                        readonly property bool selected: page.ap.corners === modelData.value
                        width: Theme.s(84); height: Theme.s(64)
                        radius: Theme.radiusControl
                        color: selected ? Theme.primaryContainer : rcArea.containsMouse ? Theme.layer3 : Theme.layer2
                        border.width: 1; border.color: selected ? Theme.primary : Theme.line
                        // Muestra de la esquina superior izquierda
                        Rectangle {
                            x: Theme.s(22); y: Theme.s(12)
                            width: Theme.s(44); height: Theme.s(28)
                            color: "transparent"
                            topLeftRadius: Theme.s(rc.modelData.r)
                            border.width: Theme.s(2); border.color: rc.selected ? Theme.primary : Theme.textDim
                        }
                        Rectangle { x: Theme.s(22) + Theme.s(2); y: Theme.s(12) + Theme.s(26); width: Theme.s(44); height: Theme.s(4); color: rc.color }
                        Rectangle { x: Theme.s(22) + Theme.s(42); y: Theme.s(12) + Theme.s(2); width: Theme.s(4); height: Theme.s(28); color: rc.color }
                        Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.s(6) }
                            text: rc.modelData.label; font.pixelSize: Theme.s(11.5); color: rc.selected ? Theme.textHi : Theme.text }
                        MouseArea { id: rcArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.ap.corners = rc.modelData.value }
                    }
                }
            }
        }
        SettingRow {
            label: "Transparency"; description: "Bar, sidebar and popovers"
            ValueSlider { value: page.ap.opacity; from: 0.5; to: 1; stepSize: 0.01; suffix: "%"; displayFactor: 100; onMoved: v => page.ap.opacity = v }
        }
        SettingRow {
            label: "Background blur"; description: page.ap.opacity >= 1 ? "Lower the transparency to see it" : "Blur what's behind the bar and panels"
            Switch { checked: page.ap.blur; onToggled: page.ap.blur = !page.ap.blur }
        }
        SettingRow {
            label: "Screen corners"; description: "Rounded corners on the monitor edges, hidden in fullscreen"
            Switch { checked: page.ap.screenCorners; onToggled: page.ap.screenCorners = !page.ap.screenCorners }
        }
        SettingRow {
            label: "Corner size"; visible: page.ap.screenCorners
            ValueSlider { value: page.ap.screenCornerRadius; from: 8; to: 40; stepSize: 1; suffix: "px"; onMoved: v => page.ap.screenCornerRadius = v }
        }
    }

    Section {
        icon: "text_fields"; title: "Type"
        SettingRow {
            divider: false
            label: "Interface font"
            Dropdown { minWidth: Theme.s(240); options: page.uiFonts; value: page.ap.font; onPicked: v => page.ap.font = v }
        }
        SettingRow {
            label: "Monospace"
            Dropdown { minWidth: Theme.s(240); options: page.monoFonts; value: page.ap.fontMono; onPicked: v => page.ap.fontMono = v }
        }
        SettingRow {
            label: "Scale"; description: "The whole shell and this window. 120–140% reads well on 2K 32\" monitors."
            Row {
                spacing: Theme.s(16)
                Segmented {
                    anchors.verticalCenter: parent.verticalCenter
                    options: [{ value: 1, label: "100" }, { value: 1.2, label: "120" }, { value: 1.35, label: "135" }, { value: 1.5, label: "150" }]
                    value: page.ap.scale
                    onPicked: v => page.ap.scale = v
                }
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; value: page.ap.scale; from: 0.75; to: 2; stepSize: 0.05; suffix: "%"; displayFactor: 100; onMoved: v => page.ap.scale = v }
            }
        }
    }
}
