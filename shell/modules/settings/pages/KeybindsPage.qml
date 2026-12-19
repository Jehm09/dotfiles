pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.modules.settings.widgets

// Atajos leídos de keybinds.lua (los que tienen description = "Categoría: acción"). Super+/ abre esto.
Page {
    id: page
    title: "Keybinds"
    description: "Read from your Hyprland config — the same binds as always."
    property var binds: []
    property string filter: ""
    property string category: "All"

    readonly property var categories: ["All", ...new Set(binds.map(b => b.cat))]
    readonly property var shown: binds.filter(b => (category === "All" || b.cat === category)
        && (!filter || (b.keys + " " + b.desc + " " + b.cat).toLowerCase().includes(filter.toLowerCase())))
    readonly property var groups: [...new Set(shown.map(b => b.cat))]

    function pretty(k) {
        const map = { SUPER: "Super", SHIFT: "Shift", CTRL: "Ctrl", ALT: "Alt", Return: "Enter", Period: ".", Slash: "/", Minus: "-", Equal: "=",
            Tab: "Tab", Space: "Space", Delete: "Del", Print: "PrtSc", "mouse:272": "Left click", "mouse:273": "Right click",
            "mouse:274": "Middle click", mouse_up: "Wheel up", mouse_down: "Wheel down", "code:82": "Num -", "code:86": "Num +",
            SUPER_L: "Super", SUPER_R: "Super" };
        return k.split("+").map(p => p.trim()).filter(Boolean).map(p => map[p] ?? (p.startsWith("XF86") ? p.slice(4) : p));
    }

    function parse(text) {
        const out = [];
        // Trozos que empiezan en cada hl.bind( (el split con lookahead no anda en el JS de QML)
        const starts = [];
        for (let i = text.indexOf("hl.bind("); i >= 0; i = text.indexOf("hl.bind(", i + 1)) starts.push(i);
        for (let n = 0; n < starts.length; n++) {
            const chunk = text.slice(starts[n], starts[n + 1] ?? text.length);
            const keys = /^hl\.bind\(\s*"([^"]+)"/.exec(chunk);
            const desc = /description\s*=\s*"([^"]+)"/.exec(chunk);
            if (!keys || !desc || desc[1].includes("[hidden]")) continue;
            const i = desc[1].indexOf(": ");
            out.push({ keys: keys[1], cat: i > 0 ? desc[1].slice(0, i) : "Other", desc: i > 0 ? desc[1].slice(i + 2) : desc[1] });
        }
        return out;
    }
    // Quita líneas comentadas antes de buscar
    function clean(t) { return t.split("\n").filter(l => !/^\s*--/.test(l)).join("\n"); }

    FileView { id: main_; path: Paths.keybindsLua; onLoaded: page.reload() }
    FileView { id: custom; path: Paths.customKeybindsLua; onLoaded: page.reload(); onLoadFailed: page.reload() }
    function reload() { binds = parse(clean(main_.text() + "\n" + custom.text())); }

    Item {
        width: parent.width; height: Theme.s(36)
        Rectangle {
            id: filterBox
            width: Theme.s(300); height: parent.height; radius: Theme.radiusControl
            color: Theme.layer1; border.width: 1; border.color: fi.activeFocus ? Theme.primary : Theme.line
            Icon { id: fic; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.textDim; size: Theme.s(18) }
            TextInput {
                id: fi
                anchors { left: fic.right; leftMargin: Theme.s(8); right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                color: Theme.textHi; font.family: Theme.font; font.pixelSize: Theme.s(13); clip: true
                onTextChanged: page.filter = text
                Component.onCompleted: forceActiveFocus()
            }
            Label { anchors.left: fi.left; anchors.verticalCenter: parent.verticalCenter; visible: !fi.text; text: "Filter by key or action"; color: Theme.textDim }
        }
        Flickable {
            anchors { left: filterBox.right; leftMargin: Theme.s(10); right: parent.right; verticalCenter: parent.verticalCenter }
            height: Theme.s(30); contentWidth: cats.width; clip: true
            Segmented { id: cats; options: page.categories; value: page.category; onPicked: v => page.category = v }
        }
    }

    Repeater {
        model: page.groups
        delegate: Section {
            id: sec
            required property string modelData
            icon: ({ Window: "select_window", Workspace: "view_carousel", Shell: "widgets", Apps: "apps", App: "apps", Utilities: "build",
                Media: "music_note", Session: "power_settings_new", Screen: "zoom_in" })[modelData] ?? "keyboard"
            title: modelData
            Repeater {
                model: page.shown.filter(b => b.cat === sec.modelData)
                delegate: SettingRow {
                    required property var modelData
                    required property int index
                    divider: index > 0
                    label: modelData.desc
                    Row {
                        spacing: Theme.s(4)
                        Repeater {
                            model: page.pretty(modelData.keys)
                            delegate: Rectangle {
                                required property string modelData
                                width: kl.implicitWidth + Theme.s(14); height: Theme.s(24); radius: Theme.radiusSmall
                                color: Theme.layer3; border.width: 1; border.color: Theme.outlineDim
                                Label { id: kl; anchors.centerIn: parent; text: modelData; font.pixelSize: Theme.s(12); font.family: Theme.fontMono; color: Theme.textHi }
                            }
                        }
                    }
                }
            }
        }
    }
}
