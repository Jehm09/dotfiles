pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Paquetes pendientes de los repos oficiales (checkupdates no toca la base de pacman).
Singleton {
    id: root
    property int count: 0

    Process {
        id: check
        command: ["bash", "-c", "command -v checkupdates >/dev/null && checkupdates 2>/dev/null | wc -l || echo 0"]
        stdout: StdioCollector { onStreamFinished: root.count = Number(text.trim()) || 0 }
    }

    Timer {
        interval: 30 * 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: check.running = true
    }
}
