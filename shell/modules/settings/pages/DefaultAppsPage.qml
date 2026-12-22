pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Default apps (mockup 09): qué app abre cada tipo de archivo o enlace. Cada fila de categoría escribe todos
// sus tipos MIME de una vez (xdg-mime → ~/.config/mimeapps.list); "Mixed" avisa si un tipo del grupo va a
// otra app. Abajo, un tipo suelto. Datos y escritura: scripts/apps/default_apps.py.
Page {
    id: page
    title: "Default apps"
    description: "What opens each kind of file or link. Changes go to ~/.config/mimeapps.list, so every app (file manager, browser downloads, terminal xdg-open) follows them."

    readonly property string script: Quickshell.shellPath("scripts/apps/default_apps.py")
    property var info: null
    readonly property var apps: info?.apps ?? ({})
    readonly property var categories: info?.categories ?? []

    Process {
        id: stateProc
        running: true
        command: ["python3", page.script, "state"]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: setProc
        onExited: { stateProc.running = true; if (page.query) lookupProc.running = true; }
    }
    function setDefault(appId, mimes) {
        if (!appId || !mimes.length || setProc.running) return;
        setProc.command = ["python3", page.script, "set", appId, ...mimes];
        setProc.running = true;
    }
    function setTerminal(appId) {
        const exec = page.apps[appId]?.exec;
        if (exec) Config.options.launcher.terminal = exec;
    }

    function appName(id) { return page.apps[id]?.name ?? id.replace(/\.desktop$/, ""); }
    function appImage(id) {
        const icon = page.apps[id]?.icon ?? "";
        if (icon.startsWith("/")) return "file://" + icon;
        return (icon && Quickshell.iconPath(icon, true)) || AppIcons.forApp(id.replace(/\.desktop$/, ""));
    }
    function appOption(id) { return { value: id, label: page.appName(id), image: page.appImage(id) || "", icon: "apps" }; }
    function options(ids) { return [...ids.map(page.appOption), { value: "__other__", label: "Other app…", icon: "add", hint: "any installed" }]; }
    // Tipos como en el mockup: si todos son de la misma familia, solo el subtipo ("png"); si no, el primero completo
    function typeChips(mimes) {
        const tops = mimes.map(m => m.split("/")[0]);
        const same = tops.every(t => t === tops[0]);
        return mimes.map((m, i) => same || (i > 0 && tops[i - 1] === tops[i]) ? m.split("/")[1] : m);
    }

    // ---------- elegir cualquier app instalada ----------
    property var otherTarget: null           // { mimes, terminal }
    function pick(target, value) {
        if (value === "__other__") { page.otherTarget = target; other.open = true; otherSearch.text = ""; return; }
        if (target.terminal) page.setTerminal(value); else page.setDefault(value, target.mimes);
    }

    // ---------- fila de categoría ----------
    component CategoryRow: Item {
        id: row
        required property var cat
        required property int index
        readonly property bool isTerminal: cat.id === "terminal"
        readonly property var defaults: (cat.mimes ?? []).map(m => m.default).filter(d => d)
        // La app de la categoría es la que más tipos tiene; si no hay ninguna, "Not set"
        readonly property string current: {
            if (isTerminal) return cat.candidates.find(i => page.apps[i]?.exec === Config.options.launcher.terminal) ?? "";
            const count = {};
            for (const d of defaults) count[d] = (count[d] ?? 0) + 1;
            return Object.keys(count).sort((a, b) => count[b] - count[a])[0] ?? "";
        }
        readonly property var mixed: (cat.mimes ?? []).filter(m => m.default && m.default !== current)
        width: parent?.width ?? 0
        implicitHeight: Math.max(Theme.s(58), info.implicitHeight + Theme.s(16))

        Rectangle { visible: row.index > 0; width: parent.width; height: 1; color: Theme.line }
        Icon { id: lead; anchors.verticalCenter: parent.verticalCenter; width: Theme.s(28); text: row.cat.icon; size: Theme.s(19); color: Theme.textDim }
        Column {
            id: info
            anchors { left: lead.right; leftMargin: Theme.s(12); right: pickBox.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
            spacing: Theme.s(2)
            Label { text: row.cat.name; color: Theme.text; font.pixelSize: Theme.s(13.5); font.weight: Font.Medium }
            Label { width: parent.width; text: row.cat.description; color: Theme.textDim; font.pixelSize: Theme.s(12) }
            // Cabe en la columna (no se mete debajo del desplegable): el texto largo pasa a otra línea
            Flow {
                id: mixedFlow
                visible: row.mixed.length > 0 && row.current !== ""
                width: parent.width
                topPadding: Theme.s(4)
                spacing: Theme.s(4)
                Icon { id: mixedIcon; text: "warning"; size: Theme.s(14); color: Theme.warn }
                Label {
                    width: Math.min(implicitWidth, mixedFlow.width - mixedIcon.width - mixedFlow.spacing)
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    text: "Mixed: " + row.mixed.slice(0, 3).map(m => `${m.ext || m.mime.split("/")[1]} opens in ${page.appName(m.default)}`).join(", ")
                          + (row.mixed.length > 3 ? ` +${row.mixed.length - 3}` : "") + " ·"
                    color: Theme.warn; font.pixelSize: Theme.s(11)
                }
                Label {
                    text: `use ${page.appName(row.current)} for all`
                    color: Theme.warn; font.pixelSize: Theme.s(11); font.underline: true
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: page.setDefault(row.current, row.cat.mimes.map(m => m.mime)) }
                }
            }
            Flow {
                visible: !row.isTerminal
                width: parent.width
                topPadding: Theme.s(4)
                spacing: Theme.s(4)
                Repeater {
                    model: page.typeChips((row.cat.mimes ?? []).map(m => m.mime))
                    Rectangle {
                        required property string modelData
                        width: chip.implicitWidth + Theme.s(12); height: Theme.s(18); radius: Theme.s(4); color: Theme.layer3
                        Label { id: chip; anchors.centerIn: parent; text: parent.modelData; font.family: Theme.fontMono; font.pixelSize: Theme.s(10.5); font.weight: Font.Medium; color: Theme.textDim }
                    }
                }
            }
        }
        Dropdown {
            id: pickBox
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: Theme.s(300); implicitHeight: Theme.s(36)
            options: page.options(row.cat.candidates)
            value: row.current
            onPicked: v => page.pick({ mimes: (row.cat.mimes ?? []).map(m => m.mime), terminal: row.isTerminal }, v)
        }
    }

    // ---------- fila de un tipo suelto ----------
    component TypeRow: Item {
        id: trow
        required property var modelData
        required property int index
        readonly property var t: modelData
        width: parent?.width ?? 0
        implicitHeight: Math.max(Theme.s(48), tinfo.implicitHeight + Theme.s(16))
        Rectangle { visible: trow.index > 0; width: parent.width; height: 1; color: Theme.line }
        Label {
            id: ext
            x: Theme.s(4); width: Theme.s(150); anchors.verticalCenter: parent.verticalCenter
            text: trow.t.ext || trow.t.mime.split("/")[1]
            font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); font.weight: Font.Medium; color: Theme.tertiary
        }
        Column {
            id: tinfo
            anchors { left: ext.right; leftMargin: Theme.s(12); right: tpick.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
            Label { width: parent.width; elide: Text.ElideRight; color: Theme.textDim; font.pixelSize: Theme.s(12.5)
                // Los x-scheme-handler son enlaces (discord://…), no archivos: solo la explicación
                text: trow.t.mime.startsWith("x-scheme-handler/") ? trow.t.comment
                    : [trow.t.mime, trow.t.category ? `follows ${trow.t.category}` : trow.t.comment].filter(x => x).join(" · ") }
            Label { visible: trow.t.missing !== ""; width: parent.width; elide: Text.ElideRight; color: Theme.warn; font.pixelSize: Theme.s(11)
                text: `${trow.t.missing} isn't installed` + (trow.t.default ? ` · opens in ${page.appName(trow.t.default)}` : "") }
        }
        Dropdown {
            id: tpick
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: Theme.s(260); implicitHeight: Theme.s(36)
            options: page.options(trow.t.candidates)
            value: trow.t.default
            onPicked: v => page.pick({ mimes: [trow.t.mime], terminal: false }, v)
        }
    }

    Section {
        icon: "star"; title: "Main apps"
        Repeater { model: page.categories.filter(c => c.group === "main"); CategoryRow { required property var modelData; cat: modelData } }
    }
    Section {
        icon: "perm_media"; title: "Media and documents"; subtitle: "Each row covers several file types"
        Repeater { model: page.categories.filter(c => c.group === "media"); CategoryRow { required property var modelData; cat: modelData } }
    }

    // ---------- por tipo ----------
    property string query: ""
    property var found: []
    Timer { id: lookupLater; interval: 250; onTriggered: { page.query = search.text.trim(); if (page.query) lookupProc.running = true; else page.found = []; } }
    Process {
        id: lookupProc
        command: ["python3", page.script, "lookup", page.query]
        stdout: StdioCollector { onStreamFinished: { try { page.found = JSON.parse(text); } catch (e) { page.found = []; } } }
    }
    Section {
        icon: "tune"; title: "By file type"; subtitle: "Override a single type, e.g. only .webp or only .md"
        Item { width: parent.width; height: Theme.s(10) }
        TextBox {
            id: search
            width: parent.width
            placeholder: "Type an extension or MIME type… (.md, webp, magnet)"
            onTextChanged: lookupLater.restart()
        }
        Label {
            visible: !page.query && (page.info?.overrides ?? []).length > 0
            topPadding: Theme.s(12); bottomPadding: Theme.s(2)
            text: "Set by you: single file types and links"; color: Theme.textDim; font.pixelSize: Theme.s(11.5); font.weight: Font.Medium
        }
        Label {
            visible: !!page.query && page.found.length === 0 && !lookupProc.running
            topPadding: Theme.s(12); bottomPadding: Theme.s(12)
            text: "No file type matches"; color: Theme.textDim
        }
        Item { width: parent.width; height: Theme.s(4) }
        Repeater { model: page.query ? page.found : (page.info?.overrides ?? []); TypeRow {} }
    }

    // ---------- cualquier app ----------
    Modal {
        id: other
        icon: "apps"; title: "Other app"
        subtitle: page.otherTarget?.terminal ? "Any installed terminal" : `For ${(page.otherTarget?.mimes ?? []).length} file type${(page.otherTarget?.mimes ?? []).length === 1 ? "" : "s"}`
        cardWidth: Theme.s(480)
        TextBox { id: otherSearch; width: parent.width; placeholder: "Search apps…" }
        Column {
            width: parent.width
            Repeater {
                model: other.open ? Object.values(page.apps)
                    .filter(a => !otherSearch.text || a.name.toLowerCase().includes(otherSearch.text.toLowerCase()) || a.id.includes(otherSearch.text.toLowerCase()))
                    .sort((a, b) => a.name.localeCompare(b.name)) : []
                Rectangle {
                    id: arow
                    required property var modelData
                    width: parent.width; height: Theme.s(40); radius: Theme.radiusSmall
                    color: am.containsMouse ? Theme.layer3 : "transparent"
                    Row {
                        x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(10)
                        AppIcon { size: Theme.s(22); source: page.appImage(arow.modelData.id); fallback: "apps"; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: arow.modelData.name; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: arow.modelData.id; color: Theme.textDim; font.pixelSize: Theme.s(11); anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { const t = page.otherTarget; other.close(); page.pick(t, arow.modelData.id); } }
                }
            }
        }
    }
}
