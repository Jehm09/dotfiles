pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.modules.settings.widgets

// Atajos de Hyprland con description = "Categoría: acción" (keybinds.lua). Super+/ abre esto.
// Los que hacen lo mismo (misma descripción) van en una sola fila. Se busca por acción o por teclas ("super tab").
Page {
    id: page
    title: "Keybinds"
    description: "Read from your Hyprland config — the same binds as always."
    property var binds: []
    property string filter: ""
    property string category: "All"

    readonly property var order: ["Apps", "Window", "Workspace", "Shell", "Media", "Screen", "Utilities", "Session"]
    readonly property var categories: ["All", ...[...new Set(binds.map(b => b.cat))].sort((a, b) => rank(a) - rank(b))]
    function rank(c) { const i = order.indexOf(c); return i < 0 ? order.length : i; }
    readonly property var tokens: filter.toLowerCase().split(/[\s+]+/).filter(Boolean)
    readonly property var shown: binds.filter(b => (category === "All" || b.cat === category) && matches(b))
    readonly property var groups: [...new Set(shown.map(b => b.cat))].sort((a, b) => rank(a) - rank(b))

    // Cada palabra tiene que estar en la acción o ser (el principio de) una de sus teclas: "super tab", "ctrl+s"
    function matches(b) {
        const text = (b.desc + " " + b.cat).toLowerCase();
        return tokens.every(t => t.length === 1 ? b.words.includes(t) : text.includes(t) || b.words.some(w => w.startsWith(t)));
    }

    readonly property var keyNames: ({ SUPER: "Super", SHIFT: "Shift", CTRL: "Ctrl", ALT: "Alt", Return: "Enter", Period: ".", Slash: "/",
        Minus: "-", Equal: "=", Tab: "Tab", Space: "Space", Delete: "Del", Escape: "Esc", Print: "PrtSc", Page_Up: "PgUp", Page_Down: "PgDn",
        BracketLeft: "[", BracketRight: "]", Semicolon: ";", Apostrophe: "'", Backslash: "\\",
        "mouse:272": "Left click", "mouse:273": "Right click", "mouse:274": "Middle click", "mouse:275": "Back button",
        "mouse:276": "Forward button", mouse_up: "Wheel up", mouse_down: "Wheel down", SUPER_L: "Super", SUPER_R: "Super",
        "code:82": "Num -", "code:86": "Num +" })
    // Otras palabras con las que se encuentra una tecla
    readonly property var keyAliases: ({ mouse_up: "scroll", mouse_down: "scroll", Return: "return", Escape: "escape", Print: "print" })
    function keyName(p) {
        const code = /^code:(\d+)$/.exec(p);
        if (code) {
            const row = [10, 11, 12, 13, 14, 15, 16, 17, 18, 19].indexOf(+code[1]);    // fila de números: código de la misma tecla
            const pad = [87, 88, 89, 83, 84, 85, 79, 80, 81, 90].indexOf(+code[1]);
            if (row >= 0) return String((row + 1) % 10);
            if (pad >= 0) return "Num " + (pad + 1) % 10;
        }
        return keyNames[p] ?? (p.startsWith("XF86") ? p.slice(4).replace(/([a-z])([A-Z])/g, "$1 $2") : p);
    }
    // Teclas de una combinación: { key: nombre de Hyprland, name: para mostrar }
    function keyParts(raw) {
        const parts = raw.map(p => ({ key: p, name: keyName(p) }));
        return parts.filter((p, i) => i === 0 || p.name !== parts[i - 1].name);    // "SUPER + SUPER_L" → Super
    }
    // Combinaciones con los mismos modificadores juntas: "Super + Ctrl + ← / PgUp" en vez de una por línea
    function byMods(combos) {
        const out = [];
        for (const c of combos) {
            const mods = c.slice(0, -1), id = mods.map(m => m.name).join("+");
            const same = out.find(g => g.id === id);
            if (same) same.keys.push(c[c.length - 1]);
            else out.push({ id: id, mods: mods, keys: [c[c.length - 1]] });
        }
        return out;
    }

    // Los atajos como los tiene Hyprland (`hyprctl binds -j`): así salen también los que keybinds.lua arma en bucles
    readonly property var modBits: [[64, "SUPER"], [4, "CTRL"], [1, "SHIFT"], [8, "ALT"]]
    function parse(list) {
        const out = [];
        for (const b of list) {
            if (!b.has_description || b.description.includes("[hidden]")) continue;
            const raw = [...modBits.filter(m => b.modmask & m[0]).map(m => m[1]), b.key || "code:" + b.keycode];
            const i = b.description.indexOf(": ");
            const cat = i > 0 ? b.description.slice(0, i) : "Other", action = i > 0 ? b.description.slice(i + 2) : b.description;
            const combo = keyParts(raw), id = combo.map(p => p.name).join("+");
            const same = out.find(x => x.cat === cat && x.desc === action);
            if (same && same.combos.some(c => c.map(p => p.name).join("+") === id)) continue;
            const words = raw.map(p => `${p} ${keyName(p)} ${keyAliases[p] ?? ""}`).join(" ").toLowerCase().split(/\s+/).filter(Boolean);
            if (same) { same.combos.push(combo); same.words.push(...words); }
            else out.push({ cat: cat, desc: action, combos: [combo], words: words });
        }
        return out;
    }
    Process {
        id: bindsProc
        running: true
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { page.binds = page.parse(JSON.parse(text)); } catch (e) { console.warn("keybinds:", e); } } }
    }
    // Al editar los atajos Hyprland recarga solo: se vuelven a pedir un momento después
    FileView { path: Paths.keybindsLua; watchChanges: true; onFileChanged: refresh.restart() }
    FileView { path: Paths.customKeybindsLua; watchChanges: true; onFileChanged: refresh.restart() }
    Timer { id: refresh; interval: 1000; onTriggered: bindsProc.running = true }

    // Distribución del teclado de este equipo (antes en General del Settings viejo): ~/.config/hypr/keyboard.lua,
    // que también usa la pantalla de login. Se aplica al instante (scripts/keyboard/set_layout.sh).
    readonly property var layouts: [
        { value: "us|", label: "English (US)" }, { value: "us|intl", label: "English (US, international with dead keys)" },
        { value: "gb|", label: "English (UK)" }, { value: "es|", label: "Spanish (Spain)" }, { value: "latam|", label: "Spanish (Latin American)" },
        { value: "br|", label: "Portuguese (Brazil)" }, { value: "pt|", label: "Portuguese (Portugal)" }, { value: "fr|", label: "French" },
        { value: "de|", label: "German" }, { value: "it|", label: "Italian" }
    ]
    readonly property string layout: {
        const m = /kb_layout\s*=\s*"([^"]*)"\s*,\s*kb_variant\s*=\s*"([^"]*)"/.exec(keyboardFile.text() ?? "");
        return m ? `${m[1]}|${m[2]}` : "us|";
    }
    FileView { id: keyboardFile; path: Paths.home + "/.config/hypr/keyboard.lua"; watchChanges: true; onFileChanged: reload() }
    Process { id: setLayout }
    Section {
        icon: "language"; title: "Keyboard layout"
        SettingRow {
            divider: false; label: "Layout"; description: "Only this computer. Applies right away; the login screen uses it too."
            Dropdown {
                minWidth: Theme.s(300)
                // Si se puso a mano una que no está en la lista, igual se muestra
                options: page.layouts.some(l => l.value === page.layout) ? page.layouts : [{ value: page.layout, label: page.layout.replace("|", " ").trim() }, ...page.layouts]
                value: page.layout
                onPicked: v => { const [l, variant] = v.split("|"); setLayout.command = ["bash", Quickshell.shellPath("scripts/keyboard/set_layout.sh"), l, variant]; setLayout.running = true; }
            }
        }
        SettingRow {
            label: "Try it"
            TextBox { width: Theme.s(300); placeholder: "Type here (ñ, ´, @, ¿…)" }
        }
    }

    Rectangle {
            id: filterBox
            width: Theme.s(360); height: Theme.s(36); radius: Theme.radiusControl
            color: Theme.layer1; border.width: 1; border.color: fi.activeFocus ? Theme.primary : Theme.line
            Icon { id: fic; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.textDim; size: Theme.s(18) }
            TextInput {
                id: fi
                anchors { left: fic.right; leftMargin: Theme.s(8); right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                color: Theme.textHi; font.family: Theme.font; font.pixelSize: Theme.s(13); clip: true
                onTextChanged: page.filter = text
                Component.onCompleted: forceActiveFocus()
                }
            Label { anchors.left: fi.left; anchors.verticalCenter: parent.verticalCenter; visible: !fi.text; text: "Filter by action or keys (e.g. super tab)"; color: Theme.textDim }
    }
    // Las categorías en su propia fila: al lado del buscador no entraban todas
    Flickable {
        width: parent.width; height: Theme.s(34); contentWidth: cats.width; clip: true
        Segmented { id: cats; options: page.categories; value: page.category; onPicked: v => page.category = v }
    }

    Repeater {
        model: page.groups
        delegate: Section {
            id: sec
            required property string modelData
            icon: ({ Window: "select_window", Workspace: "view_carousel", Shell: "widgets", Apps: "apps", Utilities: "build",
                Media: "music_note", Session: "power_settings_new", Screen: "zoom_in" })[modelData] ?? "keyboard"
            title: modelData
            Repeater {
                model: page.shown.filter(b => b.cat === sec.modelData)
                delegate: SettingRow {
                    required property var modelData
                    required property int index
                    divider: index > 0
                    id: bindRow
                    label: modelData.desc
                    // Grupos de mismos modificadores separados por "or"; si no entran en una línea, siguen abajo
                    Flow {
                        id: keys
                        readonly property real natural: Array.from(children).filter(c => c.visible && c.width > 0)
                            .reduce((sum, c, i) => sum + c.width + (i > 0 ? spacing : 0), 0)
                        width: Math.min(Theme.s(440), natural)
                        spacing: Theme.s(8)
                        Repeater {
                            model: page.byMods(bindRow.modelData.combos)
                            delegate: Row {
                                id: group
                                required property var modelData
                                required property int index
                                spacing: Theme.s(4)
                                Label { visible: group.index > 0; anchors.verticalCenter: parent.verticalCenter; text: "or"; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                                Repeater {
                                    model: group.modelData.mods
                                    delegate: Row {
                                        required property var modelData
                                        spacing: Theme.s(4)
                                        KeyCap { key: parent.modelData.key; label: parent.modelData.name }
                                        Label { anchors.verticalCenter: parent.verticalCenter; text: "+"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                                    }
                                }
                                Repeater {
                                    model: group.modelData.keys
                                    delegate: Row {
                                        required property var modelData
                                        required property int index
                                        spacing: Theme.s(4)
                                        Label { visible: parent.index > 0; anchors.verticalCenter: parent.verticalCenter; text: "/"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                                        KeyCap { key: parent.modelData.key; label: parent.modelData.name }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
