pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The shell is the polkit agent and the notification server: closes other desktops' ones holding them
// (scripts/session/claim-session.sh) and asks them to register again. In "alongside" mode it does nothing.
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
