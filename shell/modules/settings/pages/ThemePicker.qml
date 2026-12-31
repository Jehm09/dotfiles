pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Settings → Themes: wallpaper colors or a fixed theme, found by name, by accent color or by scrolling.
// Without filters: the recent ones, the rest by name and, folded, the gemstones (generated from a single hue).
Section {
    id: root
    icon: "palette"; title: "Theme"

    readonly property var palette: IiConfig.palette
    readonly property bool themeSource: palette.source === "theme"
    property string mode: Toggles.darkMode ? "dark" : "light"
    property string accent: ""          // "" = any
    property bool gemstonesOpen: false
    readonly property bool filtering: words.length > 0 || accent !== ""
    readonly property var words: search.text.toLowerCase().split(/\s+/).filter(Boolean)

    // Accent colors: hue up to which each one reaches, and the hue its dot shows
    readonly property var accents: [
        { value: "red", label: "Red", to: 15, hue: 0 }, { value: "orange", label: "Orange", to: 41, hue: 26 },
        { value: "yellow", label: "Yellow", to: 70, hue: 50 }, { value: "green", label: "Green", to: 165, hue: 130 },
        { value: "cyan", label: "Cyan", to: 204, hue: 185 }, { value: "blue", label: "Blue", to: 250, hue: 220 },
        { value: "purple", label: "Purple", to: 299, hue: 268 }, { value: "pink", label: "Pink", to: 345, hue: 322 },
        { value: "red", label: "Red", to: 361, hue: 0 }]
    readonly property var accentChips: [{ value: "", label: "Any color" }, ...accents.slice(0, -1), { value: "neutral", label: "Neutral" }]
    function accentOf(t) {
        const c = Qt.color(t.primary);
        return c.hslSaturation < 0.2 || c.hslHue < 0 ? "neutral" : accents.find(a => c.hslHue * 360 < a.to).value;
    }
    // Everything the lists need, computed once and not on every key press
    readonly property var entries: IiConfig.themes.map(t => {
        const accent = accentOf(t);
        return { theme: t, accent: accent, gemstone: t.group === "gemstone", text: `${t.name} ${t.id} ${accent} ${t.group ?? ""}`.toLowerCase() };
    })
    readonly property var found: entries.filter(e => words.every(w => e.text.includes(w)))
    readonly property var inMode: found.filter(e => e.theme.mode === mode)
    readonly property var shown: inMode.filter(e => accent === "" || e.accent === accent)
    readonly property var named: shown.filter(e => !e.gemstone).map(e => e.theme).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var gemstones: shown.filter(e => e.gemstone).map(e => e.theme)
    readonly property var recent: {
        const chosen = themeSource ? [palette.theme?.[mode]] : [];
        return [...new Set([...chosen, ...Config.options.appearance.recentThemes])]
            .map(id => IiConfig.themes.find(t => t.id === id)).filter(t => t?.mode === mode).slice(0, 3);
    }
    function countIn(m) { return found.filter(e => e.theme.mode === m && (accent === "" || e.accent === accent)).length; }
    function clearFilters() { search.text = ""; accent = ""; }

    component ThemeCard: Rectangle {
        id: card
        required property var theme
        readonly property bool chosen: root.themeSource && root.palette.theme?.[theme.mode] === theme.id
        readonly property bool active: chosen && Toggles.darkMode === (theme.mode === "dark")
        readonly property color edge: theme.fgDim
        height: Theme.s(46)
        radius: Theme.radiusControl
        color: area.pressed ? theme.surface1 : area.containsMouse ? theme.surface0 : theme.bg
        border.width: active ? 2 : 1
        border.color: active ? Theme.primary : Qt.rgba(edge.r, edge.g, edge.b, 0.25)
        Label {
            anchors { left: parent.left; leftMargin: Theme.s(12); right: marks.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            text: card.theme.name; color: card.theme.fg; font.pixelSize: Theme.s(13)
        }
        Row {
            id: marks
            anchors { right: parent.right; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
            spacing: Theme.s(4)
            Icon { visible: card.chosen; text: "check"; size: Theme.s(16); color: card.theme.primary; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: [card.theme.primary, card.theme.secondary, card.theme.tertiary, card.theme.success, card.theme.error]
                Rectangle { required property var modelData; width: Theme.s(10); height: width; radius: width / 2; color: modelData; anchors.verticalCenter: parent?.verticalCenter }
            }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: IiConfig.useTheme(card.theme) }
    }
    // A titled group. Foldable: the whole title opens and closes it
    component ThemeGroup: Column {
        id: group
        property string title
        property string note
        property var themes: []
        property bool foldable: false
        property bool open: true
        signal toggled()
        visible: themes.length > 0
        width: parent?.width ?? 0
        topPadding: Theme.s(16)
        spacing: Theme.s(8)
        Item {
            width: parent.width; height: Theme.s(28)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.s(8)
                Icon { visible: group.foldable; text: group.open ? "expand_more" : "chevron_right"; size: Theme.s(18); color: fold.containsMouse ? Theme.primary : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                Label { text: group.title; color: fold.containsMouse ? Theme.primary : Theme.text; font.pixelSize: Theme.s(13); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                Label { text: group.themes.length + (group.note ? ` · ${group.note}` : ""); color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { id: fold; anchors.fill: parent; enabled: group.foldable; hoverEnabled: enabled; cursorShape: Qt.PointingHandCursor; onClicked: group.toggled() }
        }
        Grid {
            id: grid
            visible: group.open
            width: parent.width
            columns: Math.max(2, Math.floor(width / Theme.s(250)))
            spacing: Theme.s(8)
            Repeater {
                model: group.open ? group.themes : []
                delegate: ThemeCard { required property var modelData; theme: modelData; width: (grid.width - grid.spacing * (grid.columns - 1)) / grid.columns }
            }
        }
    }

    Label {
        width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
        topPadding: Theme.s(10); bottomPadding: Theme.s(10)
        color: Theme.textDim; font.pixelSize: Theme.s(12)
        text: "Pick one dark and one light theme: the Light/Dark toggle switches between them. From the launcher: /theme tokyo dark"
    }
    // Wallpaper colors (matugen / Material You)
    ClippingRectangle {
        width: parent.width; height: Theme.s(66)
        radius: Theme.radiusControl
        color: Theme.layer2
        border.width: !root.themeSource ? 2 : 0
        border.color: Theme.primary
        WallpaperPreview { anchors.fill: parent; sourceWidth: Theme.s(900) }
        Rectangle {
            x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter
            width: wallpaperRow.implicitWidth + Theme.s(20); height: Theme.s(30); radius: Theme.radiusSmall
            color: Qt.rgba(0, 0, 0, 0.55)
            Row {
                id: wallpaperRow
                anchors.centerIn: parent
                spacing: Theme.s(6)
                Icon { visible: !root.themeSource; text: "check"; size: Theme.s(16); color: "white"; anchors.verticalCenter: parent.verticalCenter }
                Label { text: "From wallpaper"; color: "white"; font.pixelSize: Theme.s(13); anchors.verticalCenter: parent.verticalCenter }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: IiConfig.useWallpaperColors() }
    }

    Item { width: 1; height: Theme.s(16) }
    Item {
        width: parent.width; height: Theme.s(32)
        TextBox {
            id: search
            anchors { left: parent.left; right: modes.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            icon: "search"
            placeholder: "Search by name or color (e.g. tokyo, purple)"
            // Esc clears first; with nothing to clear, it does what it does in the rest of Settings
            input.Keys.onEscapePressed: event => { if (root.filtering) root.clearFilters(); else event.accepted = false; }
        }
        Segmented {
            id: modes
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            options: [{ value: "dark", label: `Dark ${root.countIn("dark")}`, icon: "dark_mode" }, { value: "light", label: `Light ${root.countIn("light")}`, icon: "light_mode" }]
            value: root.mode
            onPicked: v => root.mode = v
        }
    }
    Flow {
        width: parent.width
        topPadding: Theme.s(10)
        spacing: Theme.s(6)
        Repeater {
            model: root.accentChips
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool selected: root.accent === modelData.value
                readonly property bool empty: modelData.value !== "" && !root.inMode.some(e => e.accent === modelData.value)
                width: chipRow.implicitWidth + Theme.s(20); height: Theme.s(28)
                radius: Theme.radiusControl
                color: selected ? Theme.primaryContainer : chipArea.containsMouse ? Theme.layer3 : Theme.layer2
                opacity: empty && !selected ? 0.4 : 1
                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: Theme.s(6)
                    Rectangle {
                        visible: chip.modelData.value !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.s(10); height: width; radius: width / 2
                        color: chip.modelData.hue === undefined ? Theme.textDim : Qt.hsla(chip.modelData.hue / 360, 0.75, Toggles.darkMode ? 0.68 : 0.5, 1)
                    }
                    Label { text: chip.modelData.label; font.pixelSize: Theme.s(12); color: chip.selected ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { id: chipArea; anchors.fill: parent; enabled: !chip.empty || chip.selected; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.accent = chip.selected ? "" : chip.modelData.value }
            }
        }
    }

    ThemeGroup { title: "Recent"; themes: root.filtering ? [] : root.recent }
    ThemeGroup { title: root.filtering ? "Results" : "Themes"; themes: root.named }
    ThemeGroup {
        title: "Gemstones"; note: "each one made from a single hue"
        themes: root.gemstones
        foldable: !root.filtering
        open: root.filtering || root.gemstonesOpen
        onToggled: root.gemstonesOpen = !root.gemstonesOpen
    }
    Column {
        visible: root.filtering && root.shown.length === 0
        width: parent.width
        topPadding: Theme.s(28); bottomPadding: Theme.s(16)
        spacing: Theme.s(10)
        Label {
            readonly property string other: root.mode === "dark" ? "light" : "dark"
            anchors.horizontalCenter: parent.horizontalCenter
            text: `No ${root.mode} theme matches` + (root.countIn(other) > 0 ? ` · ${root.countIn(other)} in ${other}` : "")
            color: Theme.textDim; font.pixelSize: Theme.s(13)
        }
        ActionButton { anchors.horizontalCenter: parent.horizontalCenter; icon: "close"; text: "Clear filters"; onClicked: root.clearFilters() }
    }
    Item { width: 1; height: Theme.s(12) }
}
