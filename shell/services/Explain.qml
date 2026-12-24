pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common

// Translation of an English region (Super+Shift+E or the selector's Explain mode): runs
// scripts/images/explain-region.py (Claude Code with the subscription) and modules/region/ExplainPopup.qml shows the
// translation next to the snip, in the page's color so it blends in.
Singleton {
    id: root
    property bool active: false
    property string screenName: ""
    property var card: ({ x: 0, y: 0, w: 0 })     // popup position, in the monitor's logical coordinates
    property string status: "loading"             // loading | ready | error
    property color bg: Theme.layer2
    property string translation: ""
    property string original: ""
    property var notes: []
    property string error: ""
    property bool expanded: false

    // Chosen region (logical, relative to `screen`); k = monitor scale; src = frozen capture
    function run(screen, x, y, w, h, k, src, out, px, frozenFiles) {
        const gap = Theme.s(14), want = Theme.s(380), min = Theme.s(220);
        const right = screen.width - (x + w) - 2 * gap, left = x - 2 * gap;
        let cx, cw;
        if (right >= min) { cw = Math.min(want, right); cx = x + w + gap; }
        else if (left >= min) { cw = Math.min(want, left); cx = x - gap - cw; }
        else { cw = Math.min(want, screen.width - 2 * gap); cx = Math.max(gap, Math.min(x + (w - cw) / 2, screen.width - gap - cw)); }
        card = { x: cx, y: y, w: cw };
        // Color of the page where the popup goes (or of the snip if it doesn't fit beside it)
        const side = right >= min || left >= min;
        const bx = side ? cx : x, bw = side ? cw : w;
        const bgPx = `${Math.max(1, Math.round(bw * k))}x${Math.max(1, Math.round(h * k))}+${Math.round(bx * k)}+${Math.round(y * k)}`;

        screenName = screen.name;
        status = "loading";
        bg = Theme.layer2;
        translation = ""; original = ""; notes = []; error = ""; expanded = false;
        active = true;
        launch(["bash", "-c", "cp \"$1\" \"$2\"; a=$2 b=$3 c=$4 d=$5; shift 5; rm -f \"$@\"; exec python3 -B \"$b\" \"$a\" \"$c\" --json --bg \"$d\"",
            "_", src, out, Paths.scripts + "/images/explain-region.py", px, bgPx, ...frozenFiles]);
    }
    // Esc closes it without taking the keyboard from the window below: a Hyprland bind only while it's open.
    // Removed on load in case it was left by a shell session that closed with the popup open.
    onActiveChanged: bindEscape(active)
    Component.onCompleted: bindEscape(false)
    function bindEscape(on) {
        Quickshell.execDetached(["hyprctl", "eval", on ? 'hl.bind("Escape", hl.dsp.global("quickshell:explainClose"))' : 'hl.unbind("Escape")']);
    }
    GlobalShortcut { name: "explainClose"; description: "Close the translation popup"; onPressed: root.close() }

    function close() {
        active = false;
        pending = null;
        proc.running = false;
    }

    // A new query replaces the one in progress
    property var pending: null
    function launch(cmd) {
        if (proc.running) { pending = cmd; proc.running = false; return; }
        proc.command = cmd;
        proc.environment = env();
        proc.running = true;
    }
    // Settings → Services → Translate
    function env() {
        const t = Config.options.translate;
        return { EXPLAIN_MODEL: t.model, EXPLAIN_KEEP_DAYS: String(t.keepDays), EXPLAIN_ACCOUNT: t.account };
    }
    function handle(line) {
        let ev;
        try { ev = JSON.parse(line); } catch (e) { return; }
        if (ev.bg) bg = ev.bg;
        else if (ev.error) { error = ev.error; status = "error"; }
        else if (ev.translation !== undefined) {
            translation = ev.translation; original = ev.original; notes = ev.notes ?? [];
            status = "ready";
        }
    }
    Process {
        id: proc
        stdout: SplitParser { onRead: line => root.handle(line) }
        onExited: {
            if (root.pending) {
                command = root.pending;
                environment = root.env();
                root.pending = null;
                running = true;
            } else if (root.active && root.status === "loading") {
                root.error = "The script ended without an answer (explain.log)";
                root.status = "error";
            }
        }
    }

    IpcHandler {
        target: "explain"
        function close(): void { root.close(); }
    }
}
