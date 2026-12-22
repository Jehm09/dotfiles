pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Overlay de widgets (Super+G): si está abierto, en qué monitor, qué widgets hay y dónde.
// Los fijados quedan a la vista con el overlay cerrado, cada uno en el monitor donde se acomodó o fijó por última vez
// (entry.screen); abrir el overlay en otro monitor no los mueve.
Singleton {
    id: root
    property bool open: false
    property string screenName: ""

    readonly property var catalog: [
        { id: "crosshair", icon: "point_scan", title: "Crosshair" },
        { id: "fpsLimiter", icon: "animation", title: "MangoHud FPS" },
        { id: "floatingImage", icon: "imagesmode", title: "Floating image" },
        { id: "recorder", icon: "screen_record", title: "Recorder" },
        { id: "resources", icon: "browse_activity", title: "Resources" },
        { id: "notes", icon: "note_stack", title: "Notes" },
        { id: "volumeMixer", icon: "volume_up", title: "Volume mixer" }
    ]
    function info(id) { return catalog.find(w => w.id === id) ?? { id: id, icon: "widgets", title: id }; }

    // Posición de arranque (fracción del monitor) y si deja pasar los clics al quedar fijado
    // Como los dejó Joe en su PC (2560×1440): posición en fracciones y tamaño medido en un monitor de baseHeight de
    // alto (OverlayWidget lo achica en proporción en monitores más bajos), así queda igual en otra resolución
    readonly property real baseHeight: 1440
    readonly property var defaults: ({
        crosshair: { fx: 0.5, fy: 0.5, clickthrough: true },
        fpsLimiter: { fx: 0.81, fy: 0.12, width: 348, height: 115 },
        floatingImage: { fx: 0.86, fy: 0.3 },
        recorder: { fx: 0.14, fy: 0.22, width: 406, height: 203 },
        resources: { fx: 0.83, fy: 0.78, width: 432, height: 228, clickthrough: true },
        notes: { fx: 0.74, fy: 0.06, clickthrough: true },
        volumeMixer: { fx: 0.15, fy: 0.61, width: 408, height: 576 }
    })
    readonly property var opened: Array.from(store.opened)
    function isOpen(id) { return opened.includes(id); }
    function entry(id) {
        // baseSize: el tamaño viene de defaults (el usuario no lo cambió en este equipo)
        return Object.assign({ x: -1, y: -1, width: 0, height: 0, pinned: false, clickthrough: false, fx: 0.5, fy: 0.5 },
            defaults[id], store.widgets[id] ?? {}, { baseSize: !((store.widgets[id]?.width ?? 0) > 0) });
    }
    // Los cambios se hacen con el overlay abierto: el widget pasa a ser de ese monitor
    function update(id, values) {
        if (open && screenName) values = Object.assign({ screen: screenName }, values);
        store.widgets = Object.assign({}, store.widgets, { [id]: Object.assign({}, store.widgets[id] ?? {}, values) });
    }
    function toggleWidget(id) { store.opened = isOpen(id) ? opened.filter(w => w !== id) : opened.concat([id]); }
    function closeWidget(id) { store.opened = opened.filter(w => w !== id); }

    // Monitor de un widget fijado (los guardados antes de esto, sin `screen`: el principal)
    function screenOf(id) { return entry(id).screen || Screens.mainName; }
    function pinnedOn(name) { return opened.filter(id => entry(id).pinned && screenOf(id) === name); }
    // Lo que recibe clics con el overlay cerrado (widgets fijados sin "clics a través"): la máscara de la ventana
    property var clickable: []
    function setClickable(item, on) {
        const others = clickable.filter(i => i !== item);
        clickable = on ? others.concat([item]) : others;
    }

    signal requestCenter(string id)

    function toggle() {
        if (open) { open = false; return; }
        screenName = Screens.focused?.name ?? screenName;
        open = true;
    }

    FileView {
        path: Paths.shellState + "/overlay.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: store
            property list<string> opened: ["crosshair", "recorder", "volumeMixer", "resources", "fpsLimiter", "floatingImage"]
            // { id: { x, y, width, height, pinned, clickthrough } }
            property var widgets: ({})
        }
    }
}
