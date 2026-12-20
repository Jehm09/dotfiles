import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

Page {
    id: page
    title: "Interface"
    description: "Search, on-screen display, notifications, music player and the widget overlay."
    readonly property var l: Config.options.launcher
    readonly property var ov: Config.options.overlay
    readonly property var search: IiConfig.data?.search ?? ({})
    readonly property var algoHelp: ({ fuzzy: "Letters in order: \"vsc\" finds Visual Studio Code",
        levenshtein: "Forgives typos: \"fierfox\" finds Firefox", hybrid: "Both: letters in order and typos" })

    component TextField: Rectangle {
        id: tf
        property alias text: field.text
        signal done(string text)
        width: Theme.s(300); height: Theme.s(30); radius: Theme.radiusControl
        color: Theme.layer2; border.width: 1; border.color: field.activeFocus ? Theme.primary : Theme.line
        TextInput {
            id: field
            anchors { fill: parent; leftMargin: Theme.s(8); rightMargin: Theme.s(8) }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.s(12); clip: true
            onEditingFinished: tf.done(text)
        }
    }

    Section {
        icon: "search"; title: "Search"
        SettingRow {
            divider: false
            label: "Position"
            description: "How far down the screen the search opens"
            Segmented {
                options: [{ value: 0, label: "Top" }, { value: 0.22, label: "Upper" }, { value: 0.38, label: "Center" }]
                value: page.l.position
                onPicked: v => page.l.position = v
            }
        }
        SettingRow {
            label: "Web search"
            Segmented {
                options: [
                    { value: "https://www.google.com/search?q=", label: "Google" },
                    { value: "https://duckduckgo.com/?q=", label: "DuckDuckGo" },
                    { value: "https://search.brave.com/search?q=", label: "Brave" }
                ]
                value: page.l.webSearch
                onPicked: v => page.l.webSearch = v
            }
        }
        SettingRow { label: "Custom search URL"; description: "The query is added at the end"
            TextField { text: page.l.webSearch; onDone: t => page.l.webSearch = t } }
        SettingRow { label: "Terminal"; description: "For commands run with Shift+Enter"
            TextField { width: Theme.s(160); text: page.l.terminal; onDone: t => page.l.terminal = t } }
        SettingRow { label: "App results"
            ValueSlider { value: page.l.maxResults; from: 3; to: 15; stepSize: 1; onMoved: v => page.l.maxResults = v } }
        SettingRow { label: "Matching"; description: page.algoHelp[page.search.algorithm ?? "hybrid"]
            Segmented {
                options: [{ value: "fuzzy", label: "Fuzzy", icon: "abc" }, { value: "levenshtein", label: "Typos", icon: "spellcheck" },
                    { value: "hybrid", label: "Combined", icon: "join" }]
                value: page.search.algorithm ?? "hybrid"
                onPicked: v => IiConfig.write(".search.algorithm", v)
            } }
        // Prefijos: los mismos del shell viejo (config.json compartido)
        SettingRow { label: "Prefixes"; description: "Type one at the start. Super+V opens the clipboard, Super+. the emojis." }
        Grid {
            width: parent.width
            columns: 4
            rowSpacing: Theme.s(6); columnSpacing: Theme.s(6)
            bottomPadding: Theme.s(12)
            Repeater {
                model: [["action", "Actions", "bolt"], ["app", "Apps only", "apps"], ["clipboard", "Clipboard", "content_paste"], ["emojis", "Emojis", "mood"],
                    ["math", "Calculate", "calculate"], ["shellCommand", "Command", "terminal"], ["webSearch", "Web search", "travel_explore"]]
                Rectangle {
                    id: pfx
                    required property var modelData
                    width: (parent.width - parent.columnSpacing * 3) / 4; height: Theme.s(44)
                    radius: Theme.radiusControl; color: Theme.layer2
                    border.width: 1; border.color: pfxInput.activeFocus ? Theme.primary : Theme.line
                    Icon { id: pfxIcon; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: pfx.modelData[2]; size: Theme.s(17); color: Theme.textDim }
                    Label { anchors { left: pfxIcon.right; leftMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: pfx.modelData[1]; color: Theme.textDim }
                    TextInput {
                        id: pfxInput
                        anchors { right: parent.right; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                        width: Theme.s(28); horizontalAlignment: TextInput.AlignRight
                        text: Search.prefix[pfx.modelData[0]] ?? ""
                        maximumLength: 3
                        color: Theme.primary; font.family: Theme.fontMono; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold
                        selectByMouse: true
                        onEditingFinished: if (text.trim() && text !== Search.prefix[pfx.modelData[0]]) IiConfig.write(`.search.prefix.${pfx.modelData[0]}`, text.trim())
                    }
                }
            }
        }
        SettingRow { label: "Actions"; description: "dark, light, accentcolor, theme, todo, wallpaper, wipeclipboard, superpaste"
            Label { text: Search.prefix.action + "theme tokyo"; color: Theme.textDim; font.family: Theme.fontMono } }
    }

    // Reproductor del sidebar y de la ventana de la barra (mockup 12): pueden ser iguales o distintos
    readonly property var media: Config.options.media
    readonly property var playerStyles: [{ value: "vinyl", label: "Vinyl" }, { value: "spectrum", label: "Spectrum" }, { value: "ambient", label: "Ambient" }]
    Section {
        icon: "album"; title: "Music player"
        SettingRow { divider: false; label: "Sidebar card"; description: "Vinyl: the cover spins while it plays · Spectrum: live bars (cava) · Ambient: blurred cover behind"
            Segmented { options: page.playerStyles; value: page.media.sidebarStyle; onPicked: v => page.media.sidebarStyle = v } }
        SettingRow { label: "Bar player"; description: "The window that opens from the music chip in the bar"
            Segmented { options: page.playerStyles; value: page.media.popupStyle; onPicked: v => page.media.popupStyle = v } }
    }

    // Reconocer música (botón de la búsqueda): cada cuánto escucha y cuándo se rinde
    readonly property var music: IiConfig.data?.musicRecognition ?? ({})
    Section {
        icon: "music_note"; title: "Music recognition"
        SettingRow { divider: false; label: "Give up after"; description: "Total listening time before it stops trying"
            ValueSlider { value: page.music.timeout ?? 16; from: 8; to: 60; stepSize: 2; suffix: " s"; onMoved: v => IiConfig.write(".musicRecognition.timeout", Math.round(v)) } }
        SettingRow { label: "Try every"; description: "How often it sends a new sample"
            ValueSlider { value: page.music.interval ?? 4; from: 2; to: 10; stepSize: 1; suffix: " s"; onMoved: v => IiConfig.write(".musicRecognition.interval", Math.round(v)) } }
    }

    Section {
        icon: "folder_open"; title: "Save paths"
        SettingRow { divider: false; label: "Screen recordings"; description: "Where Super+R and the recorder widget save videos"
            TextField { text: IiConfig.data?.screenRecord?.savePath ?? ""; onDone: t => IiConfig.write(".screenRecord.savePath", t.trim()) } }
        SettingRow { label: "Screenshots"; description: "Empty = only copied to the clipboard"
            TextField { text: IiConfig.data?.screenSnip?.savePath ?? ""; onDone: t => IiConfig.write(".screenSnip.savePath", t.trim()) } }
    }
    Section {
        icon: "volume_up"; title: "On-screen display"
        SettingRow { divider: false; label: "Hide after"
            ValueSlider { value: Config.options.osd.timeout; from: 500; to: 4000; stepSize: 100; suffix: " s"; displayFactor: 0.001; decimals: 1
                onMoved: v => Config.options.osd.timeout = v } }
    }
    Section {
        icon: "notifications"; title: "Notifications"
        SettingRow { divider: false; label: "Popup duration"; description: "Critical ones stay until closed; low priority ones go a bit sooner"
            ValueSlider { value: Config.options.notifications.timeout; from: 2000; to: 12000; stepSize: 500; suffix: " s"; displayFactor: 0.001; decimals: 1
                onMoved: v => Config.options.notifications.timeout = v } }
        SettingRow { label: "Do not disturb"; description: "Only critical notifications pop up"
            Switch { checked: GlobalState.doNotDisturb; onToggled: GlobalState.doNotDisturb = !GlobalState.doNotDisturb } }
    }
    Section {
        icon: "widgets"; title: "Widget overlay"
        SettingRow { divider: false; label: "Open it"; description: "Super+G. Pinned widgets stay on screen with the overlay closed."
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Open" } onClicked: OverlayState.toggle() } }
        SettingRow { label: "Darken the screen"
            Switch { checked: page.ov.darken; onToggled: page.ov.darken = !page.ov.darken } }
        SettingRow { label: "Zoom in when opening"
            Switch { checked: page.ov.zoomIn; onToggled: page.ov.zoomIn = !page.ov.zoomIn } }
        SettingRow { label: "Pinned widgets that let clicks through"; description: "How visible they are while you play or work"
            ValueSlider { value: page.ov.clickthroughOpacity; from: 0.2; to: 1; stepSize: 0.05; suffix: "%"; displayFactor: 100
                onMoved: v => page.ov.clickthroughOpacity = v } }
        SettingRow { label: "Crosshair code"; description: "A Valorant crosshair code (Settings → Crosshair → Copy profile code in the game)"
            TextField { text: page.ov.crosshair; onDone: t => page.ov.crosshair = t.trim() } }
        SettingRow { label: "Floating image"; description: "A link or a file path; GIFs play. Empty = the default one. The mouse wheel over it changes its size."
            TextField { text: page.ov.image; onDone: t => page.ov.image = t.trim() } }
    }
}
