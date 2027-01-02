pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Appearance: where colors come from, shape (corners, transparency) and typography.
// The full theme list is in Themes; here only the most used ones.
Page {
    id: page
    title: "Appearance"
    description: "Colors from your wallpaper, shape and type."
    readonly property var ap: Config.options.appearance
    readonly property var palette: IiConfig.palette
    readonly property bool themeSource: palette.source === "theme"

    // The last 5 themes used; if there are fewer yet, filled with the chosen ones and a few known ones
    readonly property var quickThemes: {
        const ids = [...ap.recentThemes, palette.theme?.dark, palette.theme?.light, "tokyonight-dark", "catppuccin-mocha", "gruvbox-dark", "nord-nord"];
        const seen = new Set();
        return ids.map(id => IiConfig.themes.find(t => t.id === id)).filter(t => t && !seen.has(t.id) && seen.add(t.id)).slice(0, 5);
    }
    function isActive(t) { return themeSource && (t.mode === "dark" ? palette.theme?.dark : palette.theme?.light) === t.id && Toggles.darkMode === (t.mode === "dark"); }

    // Cursor: one card per family and its colors/styles in "Variant" (scripts/cursor/cursors.py)
    readonly property var cur: ap.cursor
    property var cursorFamilies: []
    readonly property var curFamily: cursorFamilies.find(f => f.variants.some(v => v.name === cur.theme)) ?? null
    readonly property var curVariant: curFamily?.variants.find(v => v.name === cur.theme) ?? null
    // What the card shows: the chosen variant, or the last one used in that family, or the first
    function shownVariant(f) {
        return f.family === curFamily?.family ? curVariant : f.variants.find(v => v.name === cur.lastVariants?.[f.family]) ?? f.variants[0];
    }
    function pickCursor(family, name) {
        cur.theme = name;
        cur.lastVariants = Object.assign({}, cur.lastVariants, { [family]: name });
        applyCursor();
    }
    function applyCursor() {
        const name = cur.leftHanded && curVariant?.mirror ? curVariant.mirror : cur.theme;
        Quickshell.execDetached([Paths.scripts + "/cursor/cursors.py", "apply", name, String(cur.size)]);
    }
    Process {
        running: true
        command: [Paths.scripts + "/cursor/cursors.py", "list"]
        stdout: StdioCollector { onStreamFinished: { try { page.cursorFamilies = JSON.parse(text); } catch (e) {} } }
    }

    // Icons: one card per installed theme, drawn with your own apps (scripts/apps/icon_themes.py)
    property var iconThemes: []
    property string pickedIcons: ""
    function pickIcons(theme) { pickedIcons = theme; Quickshell.execDetached([Paths.scripts + "/apps/icon_themes.py", "apply", theme]); }
    Process {
        running: true
        command: [Paths.scripts + "/apps/icon_themes.py", "list"]
        stdout: StdioCollector { onStreamFinished: {
            try { page.iconThemes = JSON.parse(text); } catch (e) { return; }
            page.pickedIcons = page.iconThemes.find(t => t.current)?.theme ?? "";
        } }
    }

    readonly property var families: Qt.fontFamilies()
    readonly property var uiFonts: families.filter(f => !/Nerd|Symbols|Emoji|Mono|Code|Icons|Material|Math|Braille/i.test(f)).map(f => ({ value: f, label: f, font: f }))
    readonly property var monoFonts: families.filter(f => /Mono|Code/i.test(f) && !/Propo/i.test(f)).map(f => ({ value: f, label: f, font: f }))

    Section {
        icon: "palette"; title: "Color"
        Flow {
            width: parent.width
            topPadding: Theme.s(14); bottomPadding: Theme.s(12)
            spacing: Theme.s(10)

            // Wallpaper colors
            ColorCard {
                label: "From wallpaper"
                selected: !page.themeSource
                colors: [Theme.primary, Theme.secondary, Theme.tertiary]
                onPicked: IiConfig.useWallpaperColors()
                ClippingRectangle {
                    anchors.fill: parent; radius: Theme.radiusControl; color: "transparent"
                    WallpaperPreview { anchors.fill: parent; sourceWidth: Theme.s(260); opacity: 0.85 }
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
                        // Top-left corner sample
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
            label: "Transparency"; description: "Bar and popovers"
            ValueSlider { value: page.ap.opacity; from: 0.5; to: 1; stepSize: 0.01; suffix: "%"; displayFactor: 100; onMoved: v => page.ap.opacity = v }
        }
        SettingRow {
            label: "Background blur"; description: page.ap.opacity >= 1 ? "Lower the transparency to see it" : "Blur the wallpaper behind the bar and its menus"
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
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; live: false; value: page.ap.scale; from: 0.75; to: 2; stepSize: 0.05; suffix: "%"; displayFactor: 100; onMoved: v => page.ap.scale = v }
            }
        }
    }

    Section {
        icon: "apps"; title: "Icons"
        Grid {
            id: iconGrid
            width: parent.width; columns: 3; spacing: Theme.s(8)
            topPadding: Theme.s(4); bottomPadding: Theme.s(12)
            Repeater {
                model: page.iconThemes
                Rectangle {
                    id: iconCard
                    required property var modelData
                    readonly property bool selected: modelData.theme === page.pickedIcons
                    width: (iconGrid.width - iconGrid.spacing * 2) / 3
                    height: iconCol.implicitHeight + Theme.s(20)
                    radius: Theme.radiusCard
                    color: selected ? Theme.primaryContainer : iconHover.hovered ? Theme.layer3 : Theme.layer2
                    border.width: selected ? Theme.s(2) : 1
                    border.color: selected ? Theme.primary : Theme.line
                    Column {
                        id: iconCol
                        x: Theme.s(10); y: Theme.s(10); width: parent.width - Theme.s(20)
                        spacing: Theme.s(10)
                        Grid {
                            id: sample
                            anchors.horizontalCenter: parent.horizontalCenter
                            columns: 5; spacing: Theme.s(10)
                            Repeater {
                                model: iconCard.modelData.previews
                                AppIcon { required property string modelData; size: Theme.s(28); source: "file://" + modelData }
                            }
                        }
                        Item {
                            width: parent.width; height: iconName.implicitHeight
                            Label { id: iconName; width: parent.width - covered.width - Theme.s(8); text: iconCard.modelData.label; elide: Text.ElideRight
                                color: iconCard.selected ? Theme.textOnPrimaryContainer : Theme.textHi }
                            Label { id: covered; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                text: `${iconCard.modelData.covered} of ${iconCard.modelData.total} apps`; font.pixelSize: Theme.s(11)
                                color: iconCard.selected ? Theme.textOnPrimaryContainer : Theme.textDim }
                        }
                    }
                    HoverHandler { id: iconHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: page.pickIcons(iconCard.modelData.theme) }
                }
            }
        }
        Label {
            width: parent.width; bottomPadding: Theme.s(12); wrapMode: Text.Wrap
            text: "What the theme doesn't draw keeps its own icon. Any icon theme you install shows up here."
            color: Theme.textDim; font.pixelSize: Theme.s(12)
        }
    }

    Section {
        icon: "arrow_selector_tool"; title: "Cursor"
        Grid {
            id: cursorGrid
            width: parent.width; columns: 4; spacing: Theme.s(8)
            topPadding: Theme.s(4); bottomPadding: Theme.s(12)
            Repeater {
                model: page.cursorFamilies
                Rectangle {
                    id: themeCard
                    required property var modelData
                    readonly property var shown: page.shownVariant(modelData)
                    // By name: the Repeater hands out copies, not the same objects
                    readonly property bool selected: modelData.family === page.curFamily?.family
                    width: (cursorGrid.width - cursorGrid.spacing * 3) / 4
                    height: cardCol.implicitHeight + Theme.s(18)
                    radius: Theme.s(9)
                    color: selected ? Theme.primaryContainer : cardHover.hovered ? Theme.layer3 : Theme.layer2
                    border.width: selected ? Theme.s(2) : 1
                    border.color: selected ? Theme.primary : Theme.line
                    Column {
                        id: cardCol
                        x: Theme.s(8); y: Theme.s(10); width: parent.width - Theme.s(16)
                        spacing: Theme.s(7)
                        Rectangle {
                            width: parent.width; height: Theme.s(40); radius: Theme.s(6)
                            color: Qt.lighter(Theme.layer3, 1.25)
                            Row {
                                anchors.centerIn: parent
                                spacing: (parent.width - Theme.s(28) * 4) / 5
                                Repeater {
                                    model: themeCard.shown?.previews ?? []
                                    Image {
                                        required property string modelData
                                        width: Theme.s(28); height: width
                                        source: modelData ? "file://" + modelData : ""
                                        sourceSize: Qt.size(48, 48); smooth: true; mipmap: true
                                    }
                                }
                            }
                        }
                        Item {
                            width: parent.width; height: themeName.implicitHeight
                            Label { id: themeName; width: parent.width - (countBadge.visible ? countBadge.width + Theme.s(6) : 0)
                                text: themeCard.modelData.family; elide: Text.ElideRight; font.pixelSize: Theme.s(12)
                                color: themeCard.selected ? Theme.textOnPrimaryContainer : Theme.textHi }
                            Rectangle {
                                id: countBadge
                                visible: themeCard.modelData.variants.length > 1
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                width: countLabel.implicitWidth + Theme.s(8); height: countLabel.implicitHeight; radius: Theme.s(4)
                                color: "transparent"; border.width: 1; border.color: Theme.line
                                Label { id: countLabel; anchors.centerIn: parent; text: themeCard.modelData.variants.length + " variants"
                                    font.pixelSize: Theme.s(10); color: Theme.textDim }
                            }
                        }
                    }
                    HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: if (themeCard.shown) page.pickCursor(themeCard.modelData.family, themeCard.shown.name) }
                }
            }
        }
        SettingRow {
            visible: (page.curFamily?.variants.length ?? 0) > 1
            label: "Variant"; description: "Colors and styles of " + (page.curFamily?.family ?? "")
            Flow {
                id: chips
                spacing: Theme.s(6)
                // Up to ~470 px, then wraps (Bibata: 2 rows of 3)
                readonly property real natural: {
                    let w = 0;
                    for (const c of children) if (c.width > 0) w += c.width + spacing;
                    return Math.max(0, w - spacing);
                }
                width: Math.min(Theme.s(470), natural)
                Repeater {
                    model: page.curFamily?.variants ?? []
                    Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool on: modelData.name === page.cur.theme
                        width: chipRow.implicitWidth + Theme.s(16); height: Theme.s(30); radius: height / 2
                        color: on ? Theme.primaryContainer : chipHover.hovered ? Theme.layer3 : Theme.layer2
                        border.width: 1; border.color: on ? Theme.primary : Theme.line
                        Row {
                            id: chipRow
                            x: Theme.s(6); anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.s(6)
                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Theme.s(18); height: width
                                source: chip.modelData.previews[0] ? "file://" + chip.modelData.previews[0] : ""
                                sourceSize: Qt.size(48, 48); smooth: true; mipmap: true
                            }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: chip.modelData.label
                                color: chip.on ? Theme.textHi : Theme.text }
                        }
                        HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: page.pickCursor(page.curFamily.family, chip.modelData.name) }
                    }
                }
            }
        }
        SettingRow {
            label: "Size"; description: "24 is the usual on a 2K 32\" monitor"
            Segmented { options: [24, 32, 40, 48].map(n => ({ value: n, label: String(n) })); value: page.cur.size
                onPicked: v => { page.cur.size = v; page.applyCursor(); } }
        }
        SettingRow {
            label: "Left-handed"; description: "Mirrored version, for variants that have one"
            Switch { checked: page.cur.leftHanded; onToggled: { page.cur.leftHanded = !page.cur.leftHanded; page.applyCursor(); } }
        }
        SettingRow {
            label: "How it looks"; description: "At the chosen size"
            Rectangle {
                width: bigRow.implicitWidth + Theme.s(28); height: bigRow.implicitHeight + Theme.s(20)
                radius: Theme.s(8); color: Qt.lighter(Theme.layer3, 1.25)
                Row {
                    id: bigRow
                    anchors.centerIn: parent
                    spacing: Theme.s(18)
                    Repeater {
                        model: page.curVariant?.previews ?? []
                        // Real size: the cursor's (screen px), not scaled with the UI
                        Image {
                            required property string modelData
                            width: page.cur.size; height: width
                            source: modelData ? "file://" + modelData : ""
                            sourceSize: Qt.size(48, 48); smooth: true; mipmap: true
                            mirror: page.cur.leftHanded && !!page.curVariant?.mirror
                        }
                    }
                }
            }
        }
    }
}
