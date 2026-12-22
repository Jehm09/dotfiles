pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Pantalla de inicio (greeter.qml): mantiene al día la copia que lee el greeter en /var/lib/greeter/shared
// (scripts/greeter/sync-greeter.sh, sin sudo) al cambiar la config o los colores, e instala con pkexec
// (scripts/greeter/install-greeter.sh) la copia del shell en /usr/share/dotfiles-greeter/shell.
Singleton {
    id: root

    function load() {}   // shell.qml lo toca para que arranque

    readonly property string greeter: IiConfig.data?.lock?.login?.greeter ?? "sysc"     // sysc | quickshell
    readonly property string monitors: IiConfig.data?.lock?.login?.monitors ?? "main"   // main | all
    function set(key, value) { IiConfig.write(".lock.login." + key, value); syncSoon(); }

    function syncSoon() { debounce.restart(); }
    Timer {
        id: debounce
        interval: 2000
        running: true   // una pasada al arrancar
        onTriggered: Quickshell.execDetached([Paths.scripts + "/greeter/sync-greeter.sh"])
    }
    // Config del shell, la compartida (fondo, monitores, lock.login) y los colores de matugen
    FileView { path: Config.path; watchChanges: true; printErrors: false; onFileChanged: root.syncSoon() }
    FileView { path: Paths.iiConfigJson; watchChanges: true; printErrors: false; onFileChanged: root.syncSoon() }
    FileView { path: Paths.state + "/quickshell/user/generated/colors.json"; watchChanges: true; printErrors: false; onFileChanged: root.syncSoon() }

    // --- instalación ---
    property string installState: "checking"   // checking | missing | stale | ready | installing
    property string installError: ""
    function checkInstall() {
        if (installState === "installing") return;
        check.running = false;
        check.running = true;
    }
    function install() {
        if (installProc.running) return;
        installError = "";
        installState = "installing";
        installProc.running = true;
        noPrompt.restart();
    }
    // Sin agente polkit que muestre la ventana (p. ej. otro shell lo dejó tomado), pkexec espera para siempre
    // sin que se vea nada: a los 2 min se corta y se dice por qué
    property bool timedOut: false
    Timer {
        id: noPrompt
        interval: 120000
        onTriggered: if (installProc.running) { root.timedOut = true; installProc.running = false; }
    }
    Process {
        id: check
        command: ["bash", "-c", `src=$(readlink -f '${Quickshell.shellPath("")}')
            [[ -f /usr/share/dotfiles-greeter/shell/greeter.qml && -O /var/lib/greeter/shared ]] || { echo missing; exit 0; }
            diff -rq --exclude=target --exclude=.runtime --exclude=__pycache__ "$src" /usr/share/dotfiles-greeter/shell >/dev/null 2>&1 \\
                && cmp -s "$src/scripts/greeter/hyprland-greeter-config.lua" /etc/greetd/hyprland-greeter-config.lua \\
                && echo ready || echo stale`]
        stdout: StdioCollector { onStreamFinished: root.installState = text.trim() || "missing" }
    }
    // La contraseña la pide el agente polkit del shell (modules/polkit)
    Process {
        id: installProc
        command: ["pkexec", Paths.scripts + "/greeter/install-greeter.sh", Quickshell.env("USER")]
        stderr: StdioCollector { id: installErr }
        onExited: code => {
            noPrompt.stop();
            // 126 = cancelado o contraseña incorrecta en polkit
            if (root.timedOut) root.installError = "No password prompt appeared (the polkit agent isn't running): restart the shell and try again, or run `setup greeter apply` in a terminal";
            else if (code !== 0 && code !== 126) root.installError = installErr.text.trim() || "install-greeter.sh failed (" + code + ")";
            root.timedOut = false;
            root.installState = "checking";
            check.running = true;
            root.syncSoon();
        }
    }
}
