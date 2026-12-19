pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Actualización del sistema con `setup update system` del repo dotfiles (el mismo backend del shell de
// end-4): paquetes pendientes (repos + AUR), noticias de Arch, reinicio pendiente, .pacnew y Secure Boot
// con --status; la corrida va en segundo plano (--background) con la contraseña de sudo validada acá, y
// su avance se lee de system-update.json. Lo usan el indicador de la barra y Settings → Update.
Singleton {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string lastRunFile: Paths.state + "/dotfiles/system-update.json"
    readonly property string runLockFile: runtimeDir + "/dotfiles-system-update.lock"
    // system-update.sh lo busca durante la cuenta regresiva de apagado/reinicio
    readonly property string cancelPowerFile: runtimeDir + "/dotfiles-system-update.cancel-power"

    // El shell vive en <repo>/shell: el repo es la carpeta de arriba (resuelta, ~/.config/... es un symlink)
    property string repoDir: ""
    readonly property string setupPath: repoDir ? repoDir + "/setup" : ""
    property var status: null
    property string error: ""
    property var lastRun: null
    property bool lockAlive: false
    property string authState: "idle"      // idle | checking | wrong | failed
    property string pendingThen: ""        // "" | poweroff | reboot | windows
    property string passFile: ""
    property string password: ""
    signal launched()

    readonly property bool checking: statusProc.running
    property bool starting: false
    property real launchedAt: 0
    // El state file dice "running" para siempre si el proceso murió a mitad: manda el lock
    readonly property bool running: lastRun?.state === "running" && lockAlive
    readonly property int powerAt: lastRun?.powerAt ?? 0
    readonly property bool powerPending: powerAt > 0 && lockAlive
    property int powerSecondsLeft: 0
    property bool powerCancelled: false
    readonly property bool busy: starting || running || powerPending
    readonly property string currentStep: lastRun?.state === "running" ? (lastRun?.step ?? "") : ""
    readonly property var steps: lastRun?.state === "running" ? (lastRun?.steps ?? []) : []
    readonly property int stepIndex: steps.indexOf(currentStep)
    property string logTail: ""

    readonly property var repoPackages: status?.repo?.packages ?? []
    readonly property var aurPackages: status?.aur?.packages ?? []
    readonly property int count: repoPackages.length + aurPackages.length
    // Solo con los dos chequeos bien: si uno falló (sin red) no se sabe y se deja actualizar
    readonly property bool upToDate: (status?.repo?.checked ?? false) && (status?.aur?.checked ?? false) && count === 0
    readonly property var news: status?.news ?? []
    readonly property var rebootReasons: status?.rebootReasons ?? []
    readonly property var pacnew: status?.pacnew ?? []
    readonly property var unsignedBootFiles: status?.secureBoot?.unsigned ?? []
    readonly property var ignored: status?.ignored ?? []
    readonly property bool packageManagerRunning: status?.packageManagerRunning ?? false

    function refresh() {
        if (!setupPath || statusProc.running) return;
        error = "";
        statusProc.running = true;
    }
    function resetAuth() { if (!authProc.running) authState = "idle"; }

    // Valida la contraseña con sudo antes de lanzar: un error se corrige en el cuadro
    function startUpdate(then, pass) {
        if (!setupPath || running || authProc.running) return;
        pendingThen = then ?? "";
        passFile = `${runtimeDir}/dotfiles-sudo-${Date.now()}`;
        password = pass;
        authState = "checking";
        authProc.stdinEnabled = true;
        authProc.running = true;
    }
    // Sin terminal y desacoplado del shell: sigue aunque se cierre Settings o se recargue el shell
    function launchRun() {
        const args = [setupPath, "update", "system", "--background", "--sudo-pass-file", passFile];
        if (pendingThen) args.push("--then", pendingThen);
        Quickshell.execDetached(["setsid", "-f", "bash", "-c", 'exec "$@" >/dev/null 2>&1 </dev/null', "bash", ...args]);
        logTail = "";
        launchedAt = Date.now();
        powerCancelled = false;
        starting = true;
        startingTimeout.restart();
        passFileCleanup.restart();
    }
    function cancelPower() {
        if (!busy) return;
        Quickshell.execDetached(["touch", cancelPowerFile]);
        powerCancelled = true;
    }
    function openLog() {
        if (lastRun?.log) Quickshell.execDetached([Config.options.launcher.terminal, "--title", "System update log", "less", "-R", "+G", lastRun.log]);
    }
    function mergePacnew() {
        Quickshell.execDetached([Config.options.launcher.terminal, "--hold", "--title", "pacdiff", "sudo", "pacdiff"]);
    }

    Process {
        running: true
        command: ["realpath", Quickshell.shellPath("") + "/.."]
        stdout: StdioCollector { onStreamFinished: { root.repoDir = text.trim(); root.refresh(); } }
    }

    // Agregar o sacar un IgnorePkg cambia los pendientes
    FileView { path: "/etc/pacman.conf"; watchChanges: true; onFileChanged: root.refresh() }

    FileView {
        path: root.lastRunFile
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const previous = root.lastRun?.state;
                root.lastRun = JSON.parse(text());
                // Una corrida que falla al instante (preflight) termina antes de que se vea el lock
                if (root.starting && root.lastRun.state !== "running" && Date.parse(root.lastRun.started) >= root.launchedAt - 5000)
                    root.starting = false;
                if (root.lastRun.state === "running" || (root.lastRun.powerAt ?? 0) > 0) lockProc.running = true;
                else if (previous === "running") root.refresh();
            } catch (e) { root.lastRun = null; }
        }
        onLoadFailed: root.lastRun = null
    }

    Process {
        id: statusProc
        command: [root.setupPath, "update", "system", "--status"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.status = JSON.parse(text); } catch (e) { root.error = "Couldn't read the update status"; } }
        }
        onExited: code => { if (code !== 0) root.error = `Status check failed (exit code ${code})`; }
    }

    // La contraseña entra solo por stdin: sudo -k la valida y queda en un archivo 0600 de
    // $XDG_RUNTIME_DIR que el script mueve y borra al arrancar. exit 3 = incorrecta
    Process {
        id: authProc
        command: ["bash", "-c",
            'IFS= read -r pw; printf "%s\\n" "$pw" | sudo -k -S -p "" -v 2>/dev/null || exit 3; umask 077; printf "%s" "$pw" > "$1"',
            "bash", root.passFile]
        onRunningChanged: {
            if (!running) return;
            write(root.password + "\n");
            root.password = "";
            stdinEnabled = false;
        }
        onExited: code => {
            if (code === 0) { root.authState = "idle"; root.launchRun(); root.launched(); }
            else root.authState = code === 3 ? "wrong" : "failed";
        }
    }
    // Si el script no llegó a arrancar, el archivo con la contraseña no queda dando vueltas
    Timer { id: passFileCleanup; interval: 60000; onTriggered: Quickshell.execDetached(["rm", "-f", "--", root.passFile]) }

    // flock -n falla mientras una corrida tiene el lock
    Process {
        id: lockProc
        command: ["flock", "-n", root.runLockFile, "true"]
        onExited: code => { root.lockAlive = code !== 0; if (root.lockAlive) root.starting = false; }
    }
    Timer { interval: 5000; repeat: true; running: root.lastRun?.state === "running" || root.powerAt > 0; onTriggered: lockProc.running = true }
    Timer { id: startingTimeout; interval: 20000; onTriggered: root.starting = false }
    Timer {
        interval: 250; repeat: true; running: root.powerPending; triggeredOnStart: true
        onTriggered: root.powerSecondsLeft = Math.max(0, Math.ceil(root.powerAt - Date.now() / 1000))
    }

    // Última línea con texto del log, sin colores ni las barras de pacman (\r)
    Process {
        id: tailProc
        command: ["bash", "-c", 'tail -c 4096 -- "$1" | tr "\\r" "\\n" | sed "s/\\x1b\\[[0-9;]*[A-Za-z]//g" | grep -v "^[[:space:]]*$" | tail -n 1', "bash", root.lastRun?.log ?? ""]
        stdout: StdioCollector { onStreamFinished: root.logTail = text.trim() }
    }
    Timer { interval: 1000; repeat: true; running: root.running && !!root.lastRun?.log; triggeredOnStart: true
        onTriggered: if (!tailProc.running) tailProc.running = true }

    // Chequeo periódico (cada 30 min)
    Timer { interval: 30 * 60000; repeat: true; running: root.setupPath !== ""; onTriggered: root.refresh() }
}
