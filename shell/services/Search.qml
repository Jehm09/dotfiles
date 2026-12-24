pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.common

// Search logic (Super): apps, math (qalc, currencies too), command, web, clipboard,
// emoji and actions. The UI is in modules/launcher; this only builds the result list.
//
// Prefixes (configurable): "/" actions · ">" apps only · ";" clipboard · ":" emoji · "=" math · "$" command · "?" web
Singleton {
    id: root
    property bool open: false
    property string query: ""

    // Prefixes from the shared config.json (Settings → Interface → Search)
    readonly property var prefix: Object.assign({ action: "/", app: ">", clipboard: ";", emojis: ":", math: "=", shellCommand: "$", webSearch: "?" },
        IiConfig.data?.search?.prefix ?? {})
    readonly property var modeOfPrefix: ({ action: "action", app: "app", clipboard: "clipboard", emojis: "emoji", math: "math", shellCommand: "command", webSearch: "web" })
    // The longest matching prefix (in case one starts like another)
    readonly property var matched: Object.keys(modeOfPrefix).map(k => ({ mode: modeOfPrefix[k], p: String(prefix[k] ?? "") }))
        .filter(x => x.p && query.startsWith(x.p)).sort((a, b) => b.p.length - a.p.length)[0] ?? null
    readonly property string mode: matched?.mode ?? ""
    readonly property string term: (matched ? query.slice(matched.p.length) : query).trim()
    // fuzzy | levenshtein | hybrid (Settings → Interface → Search)
    readonly property string algorithm: IiConfig.data?.search?.algorithm ?? "hybrid"
    property var results: []

    function show(prefix) { query = prefix ?? ""; open = true; }
    // Close, then dispatch: releasing exclusive focus makes Hyprland give focus back to the previous
    // window (and its workspace); dispatching earlier let that return undo the change
    function closeThen(dispatch) {
        open = false;
        pendingDispatch.cmd = dispatch;
        pendingDispatch.restart();
    }
    Timer { id: pendingDispatch; property string cmd; interval: 60; onTriggered: Hyprland.dispatch(cmd) }
    function toggle(prefix) { if (open && query === (prefix ?? "")) open = false; else show(prefix); }

    // Note: inside onQueryChanged `mode`/`term` can still hold the previous value; that's why everything
    // depending on them runs in the timers.
    onQueryChanged: { debounce.restart(); mathDebounce.restart(); }
    // The text is cleared once the launcher is gone: clearing it on close made the content switch to the
    // workspaces during the fade out (e.g. Super+V then Esc showed the overview for an instant)
    onOpenChanged: {
        if (open) { clearLater.stop(); if (mode === "clipboard") clipboard.reload(); }
        else clearLater.restart();
    }
    Timer { id: clearLater; interval: 500; onTriggered: if (!root.open) root.query = "" }
    onModeChanged: if (mode === "clipboard") clipboard.reload()
    Timer { id: debounce; interval: 25; onTriggered: root.update() }

    // ---------- apps ----------
    // Times each app was opened: the most used move up the list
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
        // MangoHud only in games: Steam (and its game shortcuts, which open Steam) gets MANGOHUD=1 and its
        // games inherit it; other apps don't load the layer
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
        // Typos: "fierfox" finds Firefox (edit distance against the name or its words)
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

    // ---------- actions (/ prefix) ----------
    // args = what's typed after the name.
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
    // Pastes the last N entries in order (ydotool does the Ctrl+V)
    function superpaste(a) {
        const m = /^(\d+)(i)?/.exec((a ?? "").trim());
        if (!m) { Quickshell.execDetached(["notify-send", "-a", "Shell", "Superpaste", `Usage: ${prefix.action}superpaste 4 · ${prefix.action}superpaste 3i for images`]); return; }
        const list = clipEntries.filter(e => !m[2] || e.image).slice(0, Number(m[1])).reverse();
        const paste = "ydotool key -d 1 29:1 47:1 47:0 29:0";
        Quickshell.execDetached(["bash", "-c", "sleep 0.3; for l in \"$@\"; do printf '%s' \"$l\" | cliphist decode | wl-copy; sleep 0.1; " + paste + "; sleep 0.1; done", "_", ...list.map(e => e.line)]);
    }

    // ---------- math ----------
    property string mathResult: ""
    property string mathTerm: ""           // which text mathResult is for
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
                if (qalc.forTerm !== root.term) return;      // arrived late: something else was typed
                const r = text.trim();
                root.mathResult = r && r !== root.term && !/error/i.test(r) ? r : "";
                root.mathTerm = qalc.forTerm;
                root.update();
            }
        }
    }

    // ---------- clipboard ----------
    property var clipEntries: []
    QtObject {
        id: clipboard
        function reload() { clipProc.running = false; clipProc.running = true; }
    }
    // cliphist stores every copy (wl-paste in autostart.lua): only the db is watched, without reading it
    FileView {
        path: Paths.cache + "/cliphist/db"
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: if (root.open && root.mode === "clipboard") clipboard.reload()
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

    // ---------- results ----------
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
            // if it looks like math, the result goes first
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

    // ---------- shortcuts ----------
    IpcHandler {
        target: "search"
        // Called by the Super-release bind (if held to see the numbers, keybinds.lua doesn't call it)
        function toggle(): void { root.toggle(""); }
        function open(): void { root.show(""); }
        function close(): void { root.open = false; }
        // Opens with text already typed (e.g. ";" clipboard, ":" emoji)
        function query(text: string): void { root.show(text); }
        // For debugging: current results as "type: name"
        function dump(): string { return root.results.slice(0, 6).map(r => r.kind + ": " + r.name.slice(0, 50)).join("\n"); }
    }
    IpcHandler {
        target: "clipboard"
        // The wl-paste watchers called this before the db was watched (old sessions)
        function update(): void { if (root.open && root.mode === "clipboard") clipboard.reload(); }
        function open(): void { root.show(root.prefix.clipboard); }
    }
    // Same notice under ii's name (the wl-paste watchers from its execs.lua)
    IpcHandler {
        target: "cliphistService"
        function update(): void { if (root.open && root.mode === "clipboard") clipboard.reload(); }
    }
    GlobalShortcut { name: "searchToggle"; description: "Toggle search"; onPressed: root.toggle("") }
    GlobalShortcut { name: "overviewWorkspacesToggle"; description: "Toggle overview"; onPressed: root.toggle("") }
    GlobalShortcut { name: "overviewClipboardToggle"; description: "Clipboard history"; onPressed: root.toggle(root.prefix.clipboard) }
    GlobalShortcut { name: "overviewEmojiToggle"; description: "Emoji picker"; onPressed: root.toggle(root.prefix.emojis) }
}
