pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Claude Code accounts managed by claude-swap (cswap): list them, set aliases and add another one.
// Adding uses `cswap login`: it doesn't open the browser, it only gives the link (open it wherever that account is)
// and waits for the code the page shows. The active Claude Code account doesn't change.
Singleton {
    id: root

    // cswap is installed with uv in ~/.local/bin, outside the Hyprland session PATH
    function cswap(args) { return ["sh", "-c", 'PATH="$HOME/.local/bin:$PATH" exec cswap "$@"', "cswap", ...args]; }
    function label(a) { return a.alias ? a.alias[0].toUpperCase() + a.alias.slice(1) : a.email; }

    // ---------- list ----------
    property var accounts: []
    property bool installed: true
    property bool loaded: false
    readonly property bool busy: listProc.running
    // Usage (%) at which `cswap auto` switches accounts: its default
    readonly property int threshold: 90
    function refresh() { if (!listProc.running) listProc.running = true; }
    Process {
        id: listProc
        command: root.cswap(["list", "--json"])
        stdout: StdioCollector { onStreamFinished: {
            try { root.accounts = JSON.parse(text).accounts ?? []; root.installed = true; root.loaded = true; } catch (e) {}
        } }
        // 127: sh didn't find cswap
        onExited: code => { if (code === 127) { root.installed = false; root.loaded = true; } }
    }

    // ---------- active account (cswap switch: the one Claude Code, Zed and the rest use) ----------
    property string switching: ""     // email of the one being activated
    property string switchError: ""
    function activate(account) {
        if (switchProc.running || account.active) return;
        switching = account.email; switchError = "";
        switchProc.command = root.cswap(["switch", String(account.number)]);
        switchProc.running = true;
    }
    Process {
        id: switchProc
        stdout: StdioCollector { id: switchOut }
        stderr: StdioCollector { id: switchErr }
        onExited: code => {
            if (code !== 0) root.switchError = (switchErr.text.trim() || switchOut.text.trim()).replace(/\x1b\[[0-9;]*m/g, "").split("\n").pop() || "Could not switch";
            root.switching = "";
            root.refresh();
        }
    }

    // ---------- alias ----------
    property string aliasError: ""
    function setAlias(account, name) {
        name = name.trim();
        if (name === (account.alias ?? "")) return;
        aliasError = "";
        aliasProc.command = root.cswap(name ? ["alias", String(account.number), name] : ["alias", String(account.number), "--unset"]);
        aliasProc.running = true;
    }
    Process {
        id: aliasProc
        stderr: StdioCollector { id: aliasErr }
        onExited: code => {
            if (code !== 0) root.aliasError = aliasErr.text.trim().split("\n").pop() || "Could not set the alias";
            root.refresh();
        }
    }

    // ---------- add ----------
    // "" | starting (asking for the link) | link (waiting for the code) | verifying | done | error
    property string loginState: ""
    property string loginLink: ""
    property string loginMessage: ""
    property var loginLines: []
    function startLogin(alias) {
        if (loginProc.running) return;
        loginLink = ""; loginMessage = ""; loginLines = [];
        loginState = "starting";
        alias = (alias ?? "").trim();
        loginProc.command = root.cswap(alias ? ["login", "--alias", alias] : ["login"]);
        loginProc.running = true;
    }
    function sendCode(code) {
        code = code.trim();
        if (!code || loginState !== "link") return;
        loginState = "verifying";
        loginProc.write(code + "\n");
    }
    // SIGINT: cswap takes it as cancelled and removes its temp folder
    function cancelLogin() {
        const was = loginState;
        loginState = "";
        if (loginProc.running && was !== "done" && was !== "error") loginProc.signal(2);
    }
    function copyLink() { if (loginLink) Quickshell.execDetached(["wl-copy", loginLink]); }

    function loginLine(raw) {
        const line = raw.replace(/\x1b\[[0-9;]*m/g, "").trim();
        if (!line) return;
        loginLines = [...loginLines, line];
        const url = line.match(/https:\/\/\S+/);
        if (url && !loginLink) { loginLink = url[0]; loginState = "link"; }
    }
    Process {
        id: loginProc
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root.loginLine(line) }
        stderr: SplitParser { onRead: line => root.loginLine(line) }
        onExited: code => {
            if (root.loginState === "") return;   // cancelado
            // The last thing cswap said: "Added Account 3: …", "… Nothing was changed", or the error
            const said = root.loginLines.filter(l => !/^Paste code here/.test(l) && !/^https:/.test(l));
            const result = said.find(l => /^(Added|Updated credentials)/.test(l));
            root.loginMessage = result ?? said[said.length - 1] ?? (code === 0 ? "Done" : `cswap exited with ${code}`);
            root.loginState = code === 0 ? "done" : "error";
            root.refresh();
        }
    }
}
