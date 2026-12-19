import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

Page {
    id: page
    title: "Interface"
    description: "Search, on-screen display, notifications and the widget overlay."
    readonly property var l: Config.options.launcher
    readonly property var ov: Config.options.overlay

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
        SettingRow { label: "Prefixes"; description: "; clipboard · : emoji · = calculate · $ command · ? web"
            Label { text: "Super+V  ·  Super+." ; color: Theme.textDim; font.family: Theme.fontMono } }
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
        SettingRow { label: "Floating image"; description: "A link or a file path; GIFs play. The mouse wheel over it changes its size."
            TextField { text: page.ov.image; onDone: t => page.ov.image = t.trim() } }
    }
}
