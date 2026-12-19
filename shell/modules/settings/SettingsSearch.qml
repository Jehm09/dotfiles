pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Buscador de ajustes (Ctrl+F): busca en las páginas y en los ajustes de cada una.
Item {
    id: root
    property var pages: []
    readonly property bool active: input.activeFocus
    signal chosen(string key)
    height: Theme.s(36)

    function open() { input.forceActiveFocus(); input.selectAll(); }
    function close() { input.text = ""; input.focus = false; }

    // Ajustes sueltos que se pueden encontrar por nombre
    readonly property var settings: [
        ["appearance", "Scale / interface size", "zoom size big small 2k"],
        ["appearance", "Dark mode", "light theme"],
        ["appearance", "Color scheme", "palette tonal vibrant"],
        ["themes", "Theme transition", "animation circle glitch fade wipe dissolve wave blur reveal"],
        ["bar", "Bar modules", "layout left center right"],
        ["bar", "Start button icon", "arch logo"],
        ["bar", "Workspaces shown", "bubbles"],
        ["bar", "Media in the bar", "music chip"],
        ["bar", "Bar height", "size"],
        ["bar", "Bar style", "hug inverted corners flat floating round"],
        ["bar", "Sidebar & volume zone", "right left center side click wheel volume open sidebar area range zones"],
        ["animations", "Window animations", "open close popin slide"],
        ["animations", "Workspace animation", "switch slide"],
        ["animations", "Animation speed", "calm snappy preset"],
        ["animations", "Dim inactive windows", "dim"],
        ["background", "Wallpaper", "background image"],
        ["background", "Desktop clock", "widget cookie"],
        ["sound", "Output device", "speakers headphones"],
        ["sound", "Input device", "microphone mic"],
        ["sound", "Volume mixer", "apps streams"],
        ["network", "Wi-Fi", "wireless network"],
        ["network", "Bluetooth", "devices pair"],
        ["display", "Main monitor", "primary screen order"],
        ["display", "Workspaces per monitor", "workspace count each monitor"],
        ["display", "Cycle workspaces", "wrap circular loop rotation"],
        ["display", "FreeSync", "vrr variable refresh rate adaptive sync"],
        ["quick", "Sidebar buttons", "toggles tiles order size wide small reorder edit"],
        ["quick", "Power profile", "performance balanced saver"],
        ["quick", "Game mode", "gaming"],
        ["quick", "Do not disturb", "notifications dnd"],
        ["quick", "Keep awake", "idle inhibit"],
        ["keybinds", "Keyboard shortcuts", "keys cheatsheet"],
        ["interface", "Web search engine", "google"],
        ["interface", "Terminal", "kitty"],
        ["interface", "Volume popup", "osd"],
        ["interface", "Search position", "launcher height center"],
        ["interface", "Notification duration", "popup timeout seconds"],
        ["interface", "Widget overlay", "super g overlay widgets pinned"],
        ["interface", "Crosshair", "crosshair valorant code mira"],
        ["interface", "Floating image", "gif picture overlay"],
        ["lock", "Fingerprint", "fprint unlock"],
        ["lock", "Unlock keyring", "gnome keyring"],
        ["lock", "Preview lock screen", "test"],
        ["services", "Weather city", "location"],
        ["about", "Version", "credits end-4"]
    ]

    readonly property var results: {
        const q = input.text.trim().toLowerCase();
        if (!q) return [];
        const out = [];
        for (const p of pages)
            if ((p.title + " " + p.sub).toLowerCase().includes(q)) out.push({ key: p.key, icon: p.icon, label: p.title, where: "Page" });
        for (const [key, label, kw] of settings) {
            if ((label + " " + kw).toLowerCase().includes(q)) {
                const p = pages.find(x => x.key === key);
                out.push({ key, icon: p?.icon ?? "settings", label, where: p?.title ?? "" });
            }
        }
        return out.slice(0, 8);
    }
    property int current: 0
    onResultsChanged: current = 0

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusControl
        color: Theme.layer1
        border.width: 1
        border.color: input.activeFocus ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.5) : Theme.line
        Icon { id: ic; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.textDim; size: Theme.s(18) }
        TextInput {
            id: input
            anchors { left: ic.right; leftMargin: Theme.s(8); right: kbd.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            color: Theme.textHi
            font.family: Theme.font
            font.pixelSize: Theme.s(13)
            clip: true
            Keys.onPressed: e => {
                const n = root.results.length;
                if (e.key === Qt.Key_Down && n) root.current = (root.current + 1) % n;
                else if (e.key === Qt.Key_Up && n) root.current = (root.current - 1 + n) % n;
                else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && n) { root.chosen(root.results[root.current].key); root.close(); }
                else if (e.key === Qt.Key_Escape) root.close();
                else return;
                e.accepted = true;
            }
        }
        Label { anchors { left: input.left; verticalCenter: parent.verticalCenter }
            visible: !input.text; text: "Find a setting"; color: Theme.textDim }
        Rectangle {
            id: kbd
            anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            width: kbdLabel.implicitWidth + Theme.s(10); height: Theme.s(20); radius: Theme.radiusSmall
            color: Theme.layer3
            Label { id: kbdLabel; anchors.centerIn: parent; text: "Ctrl F"; font.pixelSize: Theme.s(11); color: Theme.textDim; font.family: Theme.fontMono }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: root.open() }
    }

    // Resultados
    Rectangle {
        y: parent.height + Theme.s(6)
        z: 100
        width: parent.width
        height: list.contentHeight + Theme.s(8)
        visible: root.active && root.results.length > 0
        radius: Theme.radiusCard
        color: Theme.layer2
        border.width: 1; border.color: Theme.line
        ListView {
            id: list
            anchors { fill: parent; margins: Theme.s(4) }
            interactive: false
            model: root.results
            delegate: Rectangle {
                id: res
                required property var modelData
                required property int index
                width: list.width; height: Theme.s(38)
                radius: Theme.radiusControl
                color: index === root.current ? Theme.layer4 : "transparent"
                Icon { id: ri; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: res.modelData.icon; color: Theme.primary; size: Theme.s(18) }
                Label { anchors { left: ri.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    text: res.modelData.label; color: Theme.textHi }
                Label { anchors { right: parent.right; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                    text: res.modelData.where; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                MouseArea {
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onEntered: root.current = res.index
                    onClicked: { root.chosen(res.modelData.key); root.close(); }
                }
            }
        }
    }
}
