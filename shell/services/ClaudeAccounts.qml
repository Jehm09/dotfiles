pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Cuentas de Claude Code que maneja claude-swap (cswap): verlas, ponerles alias y agregar otra.
// Agregar usa `cswap login`: no abre el navegador, solo da el link (se abre donde esté esa cuenta) y espera el
// código que muestra la página. La cuenta activa de Claude Code no cambia.
Singleton {
    id: root

    // cswap se instala con uv en ~/.local/bin, fuera del PATH de la sesión de Hyprland
    function cswap(args) { return ["sh", "-c", 'PATH="$HOME/.local/bin:$PATH" exec cswap "$@"', "cswap", ...args]; }
    function label(a) { return a.alias ? a.alias[0].toUpperCase() + a.alias.slice(1) : a.email; }

    // ---------- lista ----------
    property var accounts: []
    property bool installed: true
    property bool loaded: false
    readonly property bool busy: listProc.running
    // Uso (%) en el que `cswap auto` cambia de cuenta: su valor por defecto
    readonly property int threshold: 90
    function refresh() { if (!listProc.running) listProc.running = true; }
    Process {
        id: listProc
        command: root.cswap(["list", "--json"])
        stdout: StdioCollector { onStreamFinished: {
            try { root.accounts = JSON.parse(text).accounts ?? []; root.installed = true; root.loaded = true; } catch (e) {}
        } }
        // 127: sh no encontró cswap
        onExited: code => { if (code === 127) { root.installed = false; root.loaded = true; } }
    }

    // ---------- cuenta activa (cswap switch: la que usan Claude Code, Zed y lo demás) ----------
    property string switching: ""     // email de la que se está activando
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

    // ---------- agregar ----------
    // "" | starting (pidiendo el link) | link (esperando el código) | verifying | done | error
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
    // SIGINT: cswap lo toma como cancelado y borra su carpeta temporal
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
            // Lo último que dijo cswap: "Added Account 3: …", "… Nothing was changed", o el error
            const said = root.loginLines.filter(l => !/^Paste code here/.test(l) && !/^https:/.test(l));
            const result = said.find(l => /^(Added|Updated credentials)/.test(l));
            root.loginMessage = result ?? said[said.length - 1] ?? (code === 0 ? "Done" : `cswap exited with ${code}`);
            root.loginState = code === 0 ? "done" : "error";
            root.refresh();
        }
    }
}
