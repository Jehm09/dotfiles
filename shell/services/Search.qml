pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

// Lógica de la búsqueda (Super): apps, cálculo (qalc), comando, web, portapapeles (;) y emoji (:).
// La interfaz está en modules/launcher; acá solo se arma la lista de resultados.
//
// Prefijos: ";" portapapeles · ":" emoji · "=" cálculo · "$" comando · "?" web
Singleton {
    id: root
    property bool open: false
    property string query: ""

    readonly property string mode: query.startsWith(";") ? "clipboard"
        : query.startsWith(":") ? "emoji"
        : query.startsWith("=") ? "math"
        : query.startsWith("$") ? "command"
        : query.startsWith("?") ? "web" : ""
    readonly property string term: (mode ? query.slice(1) : query).trim()
    property var results: []

    function show(prefix) { query = prefix ?? ""; open = true; }
    function toggle(prefix) { if (open && query === (prefix ?? "")) open = false; else show(prefix); }

    // Ojo: dentro de onQueryChanged `mode`/`term` todavía pueden tener el valor anterior; por eso todo
    // lo que depende de ellos corre en los temporizadores.
    onQueryChanged: { debounce.restart(); mathDebounce.restart(); }
    onOpenChanged: {
        if (open) { if (mode === "clipboard") clipboard.reload(); }
        else query = "";
    }
    onModeChanged: if (mode === "clipboard") clipboard.reload()
    Timer { id: debounce; interval: 25; onTriggered: root.update() }

    // ---------- apps ----------
    // Veces que se abrió cada app: las más usadas suben en la lista
    FileView {
        id: usageFile
        path: Paths.shellState + "/launcher.json"
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter { id: usage; property var counts: ({}) }
    }
    Process { running: true; command: ["mkdir", "-p", Paths.shellState] }

    function launch(entry) {
        const c = Object.assign({}, usage.counts);
        c[entry.id] = (c[entry.id] ?? 0) + 1;
        usage.counts = c;
        entry.execute();
    }

    readonly property var frequentApps: {
        const counts = usage.counts;
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && counts[e.id])
            .sort((a, b) => counts[b.id] - counts[a.id])
            .slice(0, 8);
    }

    function score(entry, q) {
        const name = entry.name.toLowerCase();
        let s = 0;
        if (name.startsWith(q)) s = 100;
        else if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) s = 80;
        else if (name.includes(q)) s = 60;
        else if ((entry.genericName ?? "").toLowerCase().includes(q)
              || (entry.keywords ?? []).some(k => k.toLowerCase().startsWith(q))
              || entry.id.toLowerCase().includes(q)) s = 40;
        else {
            // subsecuencia: "vsc" encuentra "Visual Studio Code"
            let i = 0;
            for (const ch of name) if (ch === q[i]) i++;
            if (i === q.length) s = 20;
        }
        if (s > 0) s += Math.min(30, (usage.counts[entry.id] ?? 0) * 3);
        return s;
    }

    // ---------- cálculo ----------
    property string mathResult: ""
    property string mathTerm: ""           // para qué texto es mathResult
    function mathWanted() {
        return mode === "math" || (mode === "" && /\d/.test(term) && /[+\-*\/^%()]|\bto\b|\bin\b|sqrt|sin|cos|log/.test(term));
    }
    Timer {
        id: mathDebounce
        interval: 120
        onTriggered: {
            if (!root.term || !root.mathWanted()) return;
            qalc.running = false;
            qalc.forTerm = root.term;
            qalc.command = ["qalc", "-t", "--", root.term];
            qalc.running = true;
        }
    }
    Process {
        id: qalc
        property string forTerm
        stdout: StdioCollector {
            onStreamFinished: {
                if (qalc.forTerm !== root.term) return;      // llegó tarde: ya se escribió otra cosa
                const r = text.trim();
                root.mathResult = r && r !== root.term && !/error/i.test(r) ? r : "";
                root.mathTerm = qalc.forTerm;
                root.update();
            }
        }
    }

    // ---------- portapapeles ----------
    property var clipEntries: []
    QtObject {
        id: clipboard
        function reload() { clipProc.running = false; clipProc.running = true; }
    }
    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.clipEntries = text.split("\n").filter(l => l.length > 0).map(line => {
                    const tab = line.indexOf("\t");
                    const content = line.slice(tab + 1);
                    const image = /^\[\[ binary data .* (png|jpe?g|webp|bmp|gif) /i.exec(content);
                    return { line, id: line.slice(0, tab), content, image: !!image, ext: image ? image[1] : "" };
                });
                if (root.mode === "clipboard") root.update();
            }
        }
    }
    function copyClip(item) {
        Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | cliphist decode | wl-copy", "_", item.line]);
    }
    function deleteClip(item) {
        Quickshell.execDetached(["bash", "-c", "printf '%s' \"$1\" | cliphist delete", "_", item.line]);
        clipEntries = clipEntries.filter(e => e.id !== item.id);
        update();
    }
    function clearClipboard() {
        Quickshell.execDetached(["cliphist", "wipe"]);
        clipEntries = [];
        update();
    }

    // ---------- emoji ----------
    property var emojis: []
    FileView {
        path: Paths.scripts + "/search/fuzzel-emoji.sh"
        onLoaded: {
            const data = text().split("### DATA ###\n")[1] ?? "";
            root.emojis = data.split("\n").filter(Boolean).map(l => {
                const sp = l.indexOf(" ");
                return { emoji: l.slice(0, sp), name: l.slice(sp + 1) };
            });
        }
    }

    // ---------- resultados ----------
    function act(kind, icon, name, desc, action, run, extra) {
        return Object.assign({ kind, icon, name, desc, action, run }, extra ?? {});
    }

    function update() {
        const q = term.toLowerCase();
        const out = [];
        const max = Config.options.launcher.maxResults;

        if (mode === "clipboard") {
            const list = q ? clipEntries.filter(e => e.content.toLowerCase().includes(q)) : clipEntries;
            for (const e of list.slice(0, 80))
                out.push(act("clipboard", e.image ? "image" : "content_paste", e.image ? "Image" : e.content,
                    e.image ? e.content.replace(/^\[\[ binary data /, "").replace(/ \]\]$/, "") : "", "Copy",
                    () => root.copyClip(e), { clip: e }));
            results = out;
            return;
        }
        if (mode === "emoji") {
            const words = q.split(/\s+/).filter(Boolean);
            const list = words.length ? emojis.filter(e => words.every(w => e.name.toLowerCase().includes(w))) : emojis;
            for (const e of list.slice(0, 120))
                out.push(act("emoji", "", e.name, "", "Copy", () => Quickshell.execDetached(["wl-copy", e.emoji]), { emoji: e.emoji }));
            results = out;
            return;
        }
        if (!q) { results = []; return; }

        if (mode === "" ) {
            const apps = DesktopEntries.applications.values
                .filter(e => !e.noDisplay)
                .map(e => ({ e, s: score(e, q) }))
                .filter(x => x.s > 0)
                .sort((a, b) => b.s - a.s)
                .slice(0, max);
            for (const { e } of apps)
                out.push(act("app", "", e.name, e.genericName || e.comment || "", "Open", () => root.launch(e), { entry: e }));
        }

        if (mathResult && mathTerm === term && (mode === "" || mode === "math")) {
            const m = act("math", "calculate", mathResult, term, "Copy", () => Quickshell.execDetached(["wl-copy", root.mathResult]));
            // si parece una cuenta, el resultado va primero
            if (/^[\d\s.,+\-*\/^%()]+$/.test(term) || mode === "math") out.unshift(m); else out.push(m);
        }
        if (mode === "" || mode === "command")
            out.push(act("command", "terminal", term, "Run command · Shift+Enter in a terminal", "Run",
                () => Quickshell.execDetached(["bash", "-c", root.term]), { terminal: () => root.runInTerminal(root.term) }));
        if (mode === "" || mode === "web")
            out.push(act("web", "travel_explore", term, "Search the web", "Search",
                () => Quickshell.execDetached(["xdg-open", Config.options.launcher.webSearch + encodeURIComponent(root.term)])));
        results = out;
    }

    function runInTerminal(cmd) {
        Quickshell.execDetached([Config.options.launcher.terminal, "--hold", "bash", "-c", cmd]);
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { if (root.open) debounce.restart(); }
    }

    // ---------- atajos ----------
    IpcHandler {
        target: "search"
        // La llama el atajo de soltar Super: si se mantuvo para ver los números, no abre el launcher
        function toggle(): void { if (Date.now() - GlobalState.superPeekEnd > 1000) root.toggle(""); }
        function open(): void { root.show(""); }
        function close(): void { root.open = false; }
        // Abre con un texto ya escrito (p. ej. ";" portapapeles, ":" emoji)
        function query(text: string): void { root.show(text); }
        // Para depurar: resultados actuales como "tipo: nombre"
        function dump(): string { return root.results.slice(0, 6).map(r => r.kind + ": " + r.name.slice(0, 50)).join("\n"); }
    }
    IpcHandler {
        target: "clipboard"
        // Lo llaman los watchers de wl-paste (execs.lua) en cada copia
        function update(): void { if (root.open && root.mode === "clipboard") clipboard.reload(); }
        function open(): void { root.show(";"); }
    }
    // Mismo aviso con el nombre de ii (los watchers de wl-paste de su execs.lua)
    IpcHandler {
        target: "cliphistService"
        function update(): void { if (root.open && root.mode === "clipboard") clipboard.reload(); }
    }
    GlobalShortcut { name: "searchToggle"; description: "Toggle search"; onPressed: root.toggle("") }
    GlobalShortcut { name: "overviewWorkspacesToggle"; description: "Toggle overview"; onPressed: root.toggle("") }
    GlobalShortcut { name: "overviewClipboardToggle"; description: "Clipboard history"; onPressed: root.toggle(";") }
    GlobalShortcut { name: "overviewEmojiToggle"; description: "Emoji picker"; onPressed: root.toggle(":") }
}
