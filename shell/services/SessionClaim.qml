pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// El shell es el agente polkit y el servidor de notificaciones: cierra los de otros escritorios que los tengan
// tomados (scripts/session/claim-session.sh) y avisa para registrarse de nuevo. En modo "alongside" no hace nada.
Singleton {
    id: root
    readonly property bool enabled: Quickshell.env("SHELL_DEV_ALONGSIDE") !== "1"
    signal freed(string what)       // "polkit" | "notifications"
    signal finished()

    function run() { if (enabled && !proc.running) proc.running = true; }

    Process {
        id: proc
        command: [Paths.scripts + "/session/claim-session.sh", String(Quickshell.processId)]
        stdout: SplitParser {
            onRead: line => {
                console.log("session: closed", line);
                root.freed(line.split(" ")[0]);
            }
        }
        onExited: root.finished()
    }
}
