import QtQuick
import Quickshell
import Quickshell.Io

// Miniaturas freedesktop de una carpeta de fondos: solo se cargan las que existen en el caché; las que faltan las
// hace scripts/wallpapers/thumbs.py y avisa de cada una al terminarla. Si no pudo, se usa el original reducido.
// Lo usan el selector (Super+Ctrl+T) y Settings → Background: cargar los originales (10+ MB) dejaba la grilla vacía.
Scope {
    id: root
    property string dir
    property var ready: ({})
    property int rev: 0
    property bool done: false

    function load(): void {
        proc.running = false;
        ready = {}; rev++; done = false;
        if (!dir) return;
        proc.command = [Paths.scripts + "/wallpapers/thumbs.py", dir];
        proc.running = true;
    }
    onDirChanged: load()
    Component.onCompleted: load()

    function has(path: string): bool { return rev >= 0 && ready[path] === true; }
    // Original reducido cuando thumbs.py terminó sin poder hacerla (los videos no tienen fallback)
    function fallback(path: string): bool { return !has(path) && done && !/\.(mp4|webm|mkv)$/i.test(path); }
    function source(path: string): string { return has(path) ? Paths.thumbnail(path) : fallback(path) ? Paths.fileUrl(path) : ""; }

    Process {
        id: proc
        stdout: SplitParser { onRead: line => { root.ready[line] = true; root.rev++; } }
        onExited: root.done = true
    }
}
