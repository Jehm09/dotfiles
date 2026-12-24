import QtQuick
import Quickshell.Io

// Machine name (/etc/hostname)
FileView {
    id: f
    readonly property string name: (f.loaded ? f.text() : "").trim()
    path: "/etc/hostname"
}
