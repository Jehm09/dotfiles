import QtQuick
import Quickshell.Io

// Nombre de la máquina (/etc/hostname)
FileView {
    id: f
    readonly property string name: (f.loaded ? f.text() : "").trim()
    path: "/etc/hostname"
}
