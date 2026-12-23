pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

// Lógica de la búsqueda (Super): apps, cálculo (qalc, también monedas), comando, web, portapapeles,
// emoji y acciones. La interfaz está en modules/launcher; acá solo se arma la lista de resultados.
//
// Prefijos (configurables): "/" acciones · ">" solo apps · ";" portapapeles · ":" emoji · "=" cálculo · "$" comando · "?" web
Singleton {
    id: root
    property bool open: false
    property string query: ""

    // Prefijos del config.json compartido (Settings → Interface → Search, los mismos del shell viejo)
    readonly property var prefix: Object.assign({ action: "/", app: ">", clipboard: ";", emojis: ":", math: "=", shellCommand: "$", webSearch: "?" },
        IiConfig.data?.search?.prefix ?? {})
    readonly property var modeOfPrefix: ({ action: "action", app: "app", clipboard: "clipboard", emojis: "emoji", math: "math", shellCommand: "command", webSearch: "web" })
    // El prefijo más largo que coincide (por si uno empieza como otro)
    readonly property var matched: Object.keys(modeOfPrefix).map(k => ({ mode: modeOfPrefix[k], p: String(prefix[k] ?? "") }))
        .filter(x => x.p && query.startsWith(x.p)).sort((a, b) => b.p.length - a.p.length)[0] ?? null
    readonly property string mode: matched?.mode ?? ""
    readonly property string term: (matched ? query.slice(matched.p.length) : query).trim()
    // fuzzy | levenshtein | hybrid (Settings → Interface → Search)
    readonly property string algorithm: IiConfig.data?.search?.algorithm ?? "hybrid"
    property var results: []

    function show(prefix) { query = prefix ?? ""; open = true; }
    // Cierra y después despacha: al soltar el foco exclusivo Hyprland devuelve el foco a la ventana
    // anterior (y a su workspace); si se despachara antes, ese regreso deshacía el cambio
    function closeThen(dispatch) {
        open = false;
        pendingDispatch.cmd = dispatch;
        pendingDispatch.restart();
    }
    Timer { id: pendingDispatch; property string cmd; interval: 60; onTriggered: Hyprland.dispatch(cmd) }
    function toggle(prefix) { if (open && query === (prefix ?? "")) open = false; else show(prefix); }

    // Ojo: dentro de onQueryChanged `mode`/`term` todavía pueden tener el valor anterior; por eso todo
    // lo que depende de ellos corre en los temporizadores.
    onQueryChanged: { debounce.restart(); mathDebounce.restart(); }
    // El texto se borra cuando el launcher ya se fue: si se borrara al cerrar, durante el fundido de salida
    // el contenido pasaba a los workspaces (p. ej. Super+V y Esc mostraba el overview un instante)
    onOpenChanged: {
        if (open) { clearLater.stop(); if (mode === "clipboard") clipboard.reload(); }
        else clearLater.restart();
    }
    Timer { id: clearLater; interval: 500; onTriggered: if (!root.open) root.query = "" }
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
        // MangoHud solo en los juegos: Steam (y los accesos a sus juegos, que abren Steam) va con MANGOHUD=1 y sus
        // juegos lo heredan; el resto de las apps no carga la capa
        const cmd = Array.from(entry.command ?? []);
        if (/(^|\/)steam$/.test(cmd[0] ?? "")) Quickshell.execDetached(["env", "-u", "DISABLE_MANGOHUD", "MANGOHUD=1", ...cmd]);
        else entry.execute();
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
        else if (algorithm !== "levenshtein") {
            // subsecuencia: "vsc" encuentra "Visual Studio Code"
            let i = 0;
            for (const ch of name) if (ch === q[i]) i++;
            if (i === q.length) s = 20;
        }
        // Errores de tipeo: "fierfox" encuentra Firefox (distancia de edición contra el nombre o sus palabras)
        if (s === 0 && algorithm !== "fuzzy" && q.length >= 3) {
            const words = [name, ...name.split(/[\s\-_.]+/)].map(w => w.slice(0, q.length + 1));
            const d = Math.min(...words.map(w => levenshtein(q, w)));
            if (d <= Math.max(1, Math.floor(q.length / 4))) s = 15 - d;
        }
        if (s > 0) s += Math.min(30, (usage.counts[entry.id] ?? 0) * 3);
        return s;
    }
    function levenshtein(a, b) {
        let prev = Array.from({ length: b.length + 1 }, (_, i) => i);
        for (let i = 1; i <= a.length; i++) {
            const cur = [i];
            for (let j = 1; j <= b.length; j++)
                cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
            prev = cur;
        }
        return prev[b.length];
    }

    // ---------- acciones (prefijo /) ----------
    // Las mismas del shell viejo. args = lo que se escribe después del nombre.
    readonly property var actions: [
        { name: "dark", desc: "Switch to dark mode", run: () => Quickshell.execDetached([Paths.scripts + "/colors/switchwall.sh", "--mode", "dark", "--noswitch"]) },
        { name: "light", desc: "Switch to light mode", run: () => Quickshell.execDetached([Paths.scripts + "/colors/switchwall.sh", "--mode", "light", "--noswitch"]) },
        { name: "accentcolor", desc: "Colors from a color: /accentcolor #7aa2f7 (empty = from the wallpaper)",
          run: a => Quickshell.execDetached([Paths.scripts + "/colors/switchwall.sh", "--noswitch", ...(a ? ["--color", a] : [])]) },
        { name: "theme", desc: "A fixed theme by name: /theme tokyo dark · /theme wallpaper", run: a => root.applyTheme(a) },
        { name: "todo", desc: "Add a task: /todo buy milk", run: a => { if (a) Todo.add(a); } },
        { name: "wallpaper", desc: "Pick a wallpaper", run: () => GlobalState.openSettings("background") },
        { name: "wipeclipboard", desc: "Delete the whole clipboard history", run: () => root.clearClipboard() },
        { name: "superpaste", desc: "Paste the last N entries: /superpaste 4 · /superpaste 3i (images)", run: a => root.superpaste(a) }
    ]
    function applyTheme(a) {
        const q = (a ?? "").toLowerCase().trim();
        if (!q) return;
        if (["wallpaper", "fondo", "matugen"].includes(q)) { IiConfig.useWallpaperColors(); return; }
        const words = q.split(/\s+/);
        const t = IiConfig.themes.find(x => words.every(w => `${x.name} ${x.id} ${x.mode}`.toLowerCase().includes(w)));
        if (t) IiConfig.useTheme(t);
        else Quickshell.execDetached(["notify-send", "-a", "Shell", "Themes", `No theme matches: ${a}`]);
    }
    // Pega las últimas N entradas en orden (ydotool hace el Ctrl+V)
    function superpaste(a) {
        const m = /^(\d+)(i)?/.exec((a ?? "").trim());
        if (!m) { Quickshell.execDetached(["notify-send", "-a", "Shell", "Superpaste", `Usage: ${prefix.action}superpaste 4 · ${prefix.action}superpaste 3i for images`]); return; }
        const list = clipEntries.filter(e => !m[2] || e.image).slice(0, Number(m[1])).reverse();
        const paste = "ydotool key -d 1 29:1 47:1 47:0 29:0";
        Quickshell.execDetached(["bash", "-c", "sleep 0.3; for l in \"$@\"; do printf '%s' \"$l\" | cliphist decode | wl-copy; sleep 0.1; " + paste + "; sleep 0.1; done", "_", ...list.map(e => e.line)]);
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
        if (mode === "action") {
            const [word, ...rest] = term.split(/\s+/);
            const args = rest.join(" ");
            for (const a of actions.filter(x => !word || x.name.startsWith(word.toLowerCase())))
                out.push(act("action", "bolt", prefix.action + a.name + (args && a.name === word ? " " + args : ""), a.desc, "Run", () => a.run(args)));
            results = out;
            return;
        }
        if (!q) { results = []; return; }

        if (mode === "" || mode === "app") {
            const apps = DesktopEntries.applications.values
                .filter(e => !e.noDisplay)
                .map(e => ({ e, s: score(e, q) }))
                .filter(x => x.s > 0)
                .sort((a, b) => b.s - a.s)
                .slice(0, max);
            for (const { e } of apps)
                out.push(act("app", "", e.name, e.genericName || e.comment || "", "Open", () => root.launch(e), { entry: e }));
        }

        if (mode === "app") { results = out; return; }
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
        // La llama el atajo de soltar Super (si se mantuvo para ver los números, keybinds.lua ni la llama)
        function toggle(): void { root.toggle(""); }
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
        function open(): void { root.show(root.prefix.clipboard); }
    }
    // Mismo aviso con el nombre de ii (los watchers de wl-paste de su execs.lua)
    IpcHandler {
        target: "cliphistService"
        function update(): void { if (root.open && root.mode === "clipboard") clipboard.reload(); }
    }
    GlobalShortcut { name: "searchToggle"; description: "Toggle search"; onPressed: root.toggle("") }
    GlobalShortcut { name: "overviewWorkspacesToggle"; description: "Toggle overview"; onPressed: root.toggle("") }
    GlobalShortcut { name: "overviewClipboardToggle"; description: "Clipboard history"; onPressed: root.toggle(root.prefix.clipboard) }
    GlobalShortcut { name: "overviewEmojiToggle"; description: "Emoji picker"; onPressed: root.toggle(root.prefix.emojis) }
}
