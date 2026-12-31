pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string text: ""
    FileView { id: f; path: "/proc/uptime"; blockLoading: true }
    Timer {
        interval: 60000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            f.reload();
            const s = Math.floor(Number(f.text().split(" ")[0]));
            const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
            root.text = "up " + (d ? `${d}d ` : "") + (h ? `${h}h ` : "") + `${m}m`;
        }
    }
}
