pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Mantiene al día la copia para la pantalla de inicio (scripts/greeter/sync-greeter.sh): al cambiar la config del
 * shell o los colores de matugen, con un retardo para agrupar ráfagas (arrastrar un slider, cambiar el fondo).
 */
Singleton {
    id: root

    function load() {} // fuerza la inicialización desde shell.qml

    function sync() {
        Quickshell.execDetached([Quickshell.shellPath("scripts/greeter/sync-greeter.sh")]);
    }

    function syncSoon() {
        debounce.restart();
    }

    Timer {
        id: debounce
        interval: 2000
        running: true // una pasada al arrancar
        onTriggered: root.sync()
    }

    // Al guardar/recargar la config, no al cambiar la propiedad: el archivo se escribe 50 ms después.
    Connections {
        target: Config
        function onFileUpdated() {
            debounce.restart();
        }
    }

    FileView {
        path: Directories.generatedMaterialThemePath
        watchChanges: true
        onFileChanged: debounce.restart()
    }

    // --- Instalación (scripts/greeter/install-greeter.sh como root) ----------------------------------------
    // La contraseña se pide en Settings y se revisa primero con unix_chkpwd, que no pasa por pam_faillock: una
    // contraseña mal escrita no suma intentos fallidos (con 3 la cuenta queda bloqueada 10 min). Recién con la
    // correcta se corre sudo. Un solo proceso a la vez en todo el shell.
    property string installState: "checking" // checking | missing | stale | ready | installing
    property string installError: ""
    property bool wrongPassword: false

    function checkInstall() {
        if (root.installState === "installing") return;
        checkProc.running = false;
        checkProc.running = true;
    }

    property string pendingPassword: ""
    function install(password) {
        if (installProc.running) return;
        root.installError = "";
        root.wrongPassword = false;
        root.installState = "installing";
        root.pendingPassword = password;
        installProc.stdinEnabled = true;
        installProc.running = true;
    }

    Process {
        id: checkProc
        command: ["bash", "-c", `src=$(readlink -f '${Quickshell.shellPath("")}')
            [[ -f /usr/share/dotfiles-greeter/ii/greeter.qml && -O /var/lib/greeter/shared ]] || { echo missing; exit 0; }
            diff -rq "$src" /usr/share/dotfiles-greeter/ii >/dev/null 2>&1 \\
                && cmp -s "$src/scripts/greeter/hyprland-greeter-config.lua" /etc/greetd/hyprland-greeter-config.lua \\
                && echo ready || echo stale`]
        stdout: StdioCollector {
            onStreamFinished: root.installState = text.trim() || "missing"
        }
    }

    Process {
        id: installProc
        stdinEnabled: true
        command: ["bash", "-c",
            'IFS= read -r pw; printf "%s\\0" "$pw" | /usr/bin/unix_chkpwd "$2" nullok || exit 3; '
            + 'printf "%s\\n" "$pw" | sudo -k -S -p "" "$1" "$2" || exit 4',
            "bash", Quickshell.shellPath("scripts/greeter/install-greeter.sh"), SystemInfo.username]
        stderr: StdioCollector {
            id: installStderr
        }
        onRunningChanged: {
            if (!running) return;
            write(root.pendingPassword + "\n");
            root.pendingPassword = "";
            stdinEnabled = false;
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 3) {
                root.wrongPassword = true;
            } else if (exitCode !== 0) {
                const detail = installStderr.text.trim();
                root.installError = /locked|try again|incorrect/i.test(detail) || detail === ""
                    ? Translation.tr("sudo refused it: if there were failed attempts, the account is locked for 10 minutes")
                    : detail;
            }
            root.installState = "checking";
            checkProc.running = true;
            root.syncSoon();
        }
    }
}
