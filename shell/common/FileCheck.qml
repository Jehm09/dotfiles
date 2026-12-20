import QtQuick
import Quickshell
import Quickshell.Io

// ¿Existe el archivo? Para no pedirle a Qt una imagen borrada o movida ("Error Reading Animated Image File").
Scope {
    id: root
    property string path
    property bool exists: false
    property bool checked: false
    onPathChanged: { checked = false; exists = false; proc.running = false; proc.running = path !== ""; }
    Component.onCompleted: proc.running = path !== ""
    Process {
        id: proc
        command: ["test", "-e", root.path]
        onExited: code => { root.exists = code === 0; root.checked = true; }
    }
}
