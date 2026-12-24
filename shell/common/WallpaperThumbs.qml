import QtQuick
import Quickshell
import Quickshell.Io

// freedesktop thumbnails of a wallpaper folder: only the ones in the cache are loaded; scripts/images/thumbs.py
// makes the missing ones and reports each when done. If it couldn't, the original is shown scaled down.
// Used by the picker (Super+Ctrl+T) and Settings → Background: loading the originals (10+ MB) left the grid empty.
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
        proc.command = [Paths.scripts + "/images/thumbs.py", dir];
        proc.running = true;
    }
    onDirChanged: load()
    Component.onCompleted: load()

    function has(path: string): bool { return rev >= 0 && ready[path] === true; }
    // Scaled-down original when thumbs.py finished without making it (videos have no fallback)
    function fallback(path: string): bool { return !has(path) && done && !/\.(mp4|webm|mkv)$/i.test(path); }
    function source(path: string): string { return has(path) ? Paths.thumbnail(path) : fallback(path) ? Paths.fileUrl(path) : ""; }

    Process {
        id: proc
        stdout: SplitParser { onRead: line => { root.ready[line] = true; root.rev++; } }
        onExited: root.done = true
    }
}
