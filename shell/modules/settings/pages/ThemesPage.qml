pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Themes: colors come from the wallpaper (matugen) or from a fixed theme in
// scripts/colors/themes/themes.json, a dark one and a light one (Light/Dark decides which is used).
// The picker is ThemePicker.qml; at the bottom, the engine: where colors come from and which files they're written to.
Page {
    id: page
    title: "Themes"
    description: "Colors from your wallpaper, or a fixed theme for dark and one for light. They reach the shell, Hyprland, GTK, Qt apps and the terminal."

    readonly property var palette: IiConfig.palette
    readonly property bool themeSource: palette.source === "theme"
    readonly property var themes: IiConfig.themes
    property var allTargets: []
    // With a fixed theme, VS Code and its forks aren't painted (only with the wallpaper colors)
    readonly property var targets: themeSource ? allTargets.filter(t => t.engine !== "wallpaper-only") : allTargets
    readonly property var activeTheme: themes.find(t => t.id === (Toggles.darkMode ? palette.theme?.dark : palette.theme?.light)) ?? null

    function relativeTime(ms) {
        if (!ms) return "not written yet";
        const minutes = Math.floor((Date.now() - ms) / 60000);
        if (minutes < 1) return "just now";
        if (minutes < 60) return `${minutes} min ago`;
        const hours = Math.floor(minutes / 60);
        return hours < 24 ? `${hours} h ago` : `${Math.floor(hours / 24)} d ago`;
    }

    Process {
        id: targetsProc
        running: true
        command: ["python3", Paths.scripts + "/colors/theming_targets.py"]
        stdout: StdioCollector { onStreamFinished: { try { page.allTargets = JSON.parse(text).targets; } catch (e) {} } }
    }
    // Applying a theme or wallpaper rewrites the files: re-read to show "just now"
    Connections { target: Theme; function onPrimaryChanged() { targetsRefresh.restart(); } }
    Timer { id: targetsRefresh; interval: 2500; onTriggered: targetsProc.running = true }

    ThemePicker {}

    Section {
        icon: "animation"; title: "Transition"; subtitle: "When colors or the wallpaper change"
        Flow {
            width: parent.width
            topPadding: Theme.s(12); bottomPadding: Theme.s(8)
            spacing: Theme.s(8)
            Repeater {
                model: IiConfig.transitionStyles
                delegate: Rectangle {
                    id: styleChip
                    required property var modelData
                    readonly property bool selected: IiConfig.transition === modelData.value
                    width: Theme.s(104); height: Theme.s(64)
                    radius: Theme.radiusControl
                    color: selected ? Theme.primaryContainer : chipArea.containsMouse ? Theme.layer3 : Theme.layer2
                    border.width: selected ? 2 : 0; border.color: Theme.primary
                    Column {
                        anchors.centerIn: parent
                        spacing: Theme.s(4)
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; text: styleChip.modelData.icon; size: Theme.s(22)
                            color: styleChip.selected ? Theme.textOnPrimaryContainer : Theme.textDim }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: styleChip.modelData.label; font.pixelSize: Theme.s(12)
                            color: styleChip.selected ? Theme.textOnPrimaryContainer : Theme.text }
                    }
                    MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: IiConfig.write(".appearance.themeTransition", styleChip.modelData.value) }
                }
            }
        }
        SettingRow { label: "Duration"; visible: IiConfig.transition !== "none"; description: "Fade uses about 60% of it"
            ValueSlider { value: IiConfig.transitionMs; from: 250; to: 1500; stepSize: 50; suffix: " ms"
                onMoved: v => IiConfig.write(".appearance.themeTransitionDuration", Math.round(v)) } }
    }

    // What receives the colors; read by switchwall.sh and applycolor.sh
    readonly property var wt: IiConfig.data?.appearance?.wallpaperTheming ?? ({})
    readonly property var term: wt.terminalGenerationProps ?? ({})
    Section {
        icon: "format_color_fill"; title: "Color targets"; subtitle: "Applies the next time colors change"
        SettingRow { divider: false; label: "Shell and apps"; description: "Shell, Hyprland, GTK and the apps that follow them"
            Switch { checked: page.wt.enableAppsAndShell !== false; onToggled: IiConfig.write(".appearance.wallpaperTheming.enableAppsAndShell", !checked) } }
        SettingRow { label: "Qt apps"; description: "Dolphin, Ark and other KDE / Qt apps"; opacity: page.wt.enableAppsAndShell !== false ? 1 : 0.5
            Switch { checked: page.wt.enableQtApps !== false; onToggled: IiConfig.write(".appearance.wallpaperTheming.enableQtApps", !checked) } }
        SettingRow { label: "Terminal"; description: "The 16-color palette of your terminals"; opacity: page.wt.enableAppsAndShell !== false ? 1 : 0.5
            Switch { checked: page.wt.enableTerminal !== false; onToggled: IiConfig.write(".appearance.wallpaperTheming.enableTerminal", !checked) } }
        Column {
            width: parent.width
            visible: page.wt.enableTerminal !== false
            SettingRow { label: "Dark terminal"; description: "Keep the terminal dark in light mode too"
                Switch { checked: page.term.forceDarkMode === true; onToggled: IiConfig.write(".appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode", !checked) } }
            SettingRow { label: "Terminal opacity"
                ValueSlider { value: (page.term.opacity ?? 1) * 100; from: 10; to: 100; stepSize: 5; suffix: "%"
                    onMoved: v => IiConfig.write(".appearance.wallpaperTheming.terminalGenerationProps.opacity", Math.round(v) / 100) } }
            SettingRow { label: "Harmony"; description: "How much the 16 terminal colors lean toward the accent"
                ValueSlider { value: (page.term.harmony ?? 0.6) * 100; from: 0; to: 100; stepSize: 10; suffix: "%"
                    onMoved: v => IiConfig.write(".appearance.wallpaperTheming.terminalGenerationProps.harmony", Math.round(v) / 100) } }
            SettingRow { label: "Harmonize threshold"; description: "Colors farther than this from the accent are left alone"
                ValueSlider { value: page.term.harmonizeThreshold ?? 100; from: 0; to: 100; stepSize: 10
                    onMoved: v => IiConfig.write(".appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold", Math.round(v)) } }
            SettingRow { label: "Text boost"; description: "Brighter foreground for readability"
                ValueSlider { value: (page.term.termFgBoost ?? 0.35) * 100; from: 0; to: 100; stepSize: 5; suffix: "%"
                    onMoved: v => IiConfig.write(".appearance.wallpaperTheming.terminalGenerationProps.termFgBoost", Math.round(v) / 100) } }
        }
    }

    // ---------- engine ----------
    component FlowNode: Rectangle {
        id: node
        property string label
        property bool highlighted: false
        default property alias visual: visualArea.data
        width: Theme.s(170); height: Theme.s(100)
        radius: Theme.radiusCard
        color: Theme.layer2
        border.width: highlighted ? 2 : 0
        border.color: Theme.primary
        Item { id: visualArea; anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: Theme.s(14) } height: Theme.s(44) }
        Label { anchors { bottom: parent.bottom; bottomMargin: Theme.s(12); horizontalCenter: parent.horizontalCenter }
            width: parent.width - Theme.s(16); horizontalAlignment: Text.AlignHCenter
            text: node.label; color: Theme.text; font.pixelSize: Theme.s(13); font.weight: node.highlighted ? Font.Medium : Font.Normal }
    }
    // Three dots lighting up in sequence: the colors passing from one step to the next
    component FlowDots: Row {
        id: dots
        property int lit: 0
        spacing: Theme.s(5)
        anchors.verticalCenter: parent?.verticalCenter
        Timer { running: dots.visible; repeat: true; interval: 350; onTriggered: dots.lit = (dots.lit + 1) % 3 }
        Repeater { model: 3; Rectangle { required property int index; width: Theme.s(5); height: width; radius: width / 2; color: Theme.primary
            opacity: index === dots.lit ? 1 : 0.25; Behavior on opacity { NumberAnimation { duration: 250 } } } }
    }
    component Dots: Row {
        id: sw
        property var colors: []
        spacing: Theme.s(4)
        Repeater { model: sw.colors; Rectangle { required property var modelData; width: Theme.s(10); height: width; radius: width / 2; color: modelData; anchors.verticalCenter: parent.verticalCenter } }
    }

    Section {
        icon: "auto_awesome"; title: "Theming engine"
        Item {
            width: parent.width; height: flow.height + Theme.s(28)
            Row {
                id: flow
                anchors.centerIn: parent
                spacing: Theme.s(16)
                FlowNode {
                    label: page.themeSource ? (page.activeTheme?.name ?? "Theme") : "Wallpaper"
                    ClippingRectangle {
                        visible: !page.themeSource
                        anchors.centerIn: parent
                        width: Theme.s(72); height: Theme.s(44); radius: Theme.radiusSmall
                        WallpaperPreview { anchors.fill: parent; sourceWidth: Theme.s(144) }
                    }
                    Icon { visible: page.themeSource; anchors.centerIn: parent; text: "palette"; size: Theme.s(30); color: page.activeTheme?.primary ?? Theme.primary }
                }
                FlowDots {}
                FlowNode {
                    highlighted: true
                    label: page.themeSource ? "Theme builder" : "Matugen"
                    Dots { anchors.centerIn: parent; colors: [Theme.primary, Theme.secondary, Theme.tertiary, Theme.primaryContainer, Theme.layer3, Theme.error] }
                }
                FlowDots {}
                FlowNode {
                    label: `${page.targets.filter(t => t.exists).length} files`
                    Icon { anchors.centerIn: parent; text: "description"; size: Theme.s(30); color: Theme.text }
                }
            }
        }
        Label {
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            bottomPadding: Theme.s(8)
            color: Theme.textDim; font.pixelSize: Theme.s(12)
            text: page.themeSource
                ? "The chosen theme's palette is turned into Material colors and written into these files when you switch theme or Light/Dark. Click one to open it."
                : "When you change the wallpaper, Matugen extracts its colors and writes them into these files. Click one to open it."
        }
        Grid {
            id: files
            width: parent.width
            columns: 3
            spacing: Theme.s(6)
            bottomPadding: Theme.s(10)
            Repeater {
                model: page.targets
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    width: (files.width - files.spacing * 2) / 3; height: Theme.s(46)
                    radius: Theme.radiusControl
                    color: ch.containsMouse && modelData.exists ? Theme.layer3 : Theme.layer2
                    opacity: modelData.exists ? 1 : 0.5
                    Icon { id: ci; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: chip.modelData.icon; color: Theme.primary; size: Theme.s(19) }
                    Column {
                        anchors { left: ci.right; leftMargin: Theme.s(10); right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                        Label { width: parent.width; text: chip.modelData.name; font.pixelSize: Theme.s(12.5); color: Theme.text }
                        Label { width: parent.width; text: `${chip.modelData.file} · ${page.relativeTime(chip.modelData.modified)}`; font.family: Theme.fontMono; font.pixelSize: Theme.s(10.5); color: Theme.textDim }
                    }
                    MouseArea { id: ch; anchors.fill: parent; hoverEnabled: true; enabled: chip.modelData.exists; cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached([Paths.scripts + "/apps/open-in-editor.sh", chip.modelData.path]) }
                    ToolTipLabel { text: chip.modelData.path; shown: ch.containsMouse }
                }
            }
        }
    }
}
