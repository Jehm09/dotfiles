pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Lista de tareas del sidebar. Se guarda en ~/.local/state/shell/todo.json.
Singleton {
    id: root
    readonly property var items: adapter.items
    readonly property int pending: items.filter(i => !i.done).length

    function save(list) { adapter.items = list; }
    function add(text) {
        const t = text.trim();
        if (t) save([{ text: t, done: false, created: Date.now() }, ...items]);
    }
    function toggle(i) {
        const list = items.slice();
        list[i] = Object.assign({}, list[i], { done: !list[i].done });
        // las hechas bajan al final
        save(list.filter(x => !x.done).concat(list.filter(x => x.done)));
    }
    function remove(i) { save(items.filter((_, j) => j !== i)); }
    function clearDone() { save(items.filter(x => !x.done)); }

    Process { running: true; command: ["mkdir", "-p", Paths.shellState] }
    FileView {
        path: Paths.shellState + "/todo.json"
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter { id: adapter; property var items: [] }
    }
}
