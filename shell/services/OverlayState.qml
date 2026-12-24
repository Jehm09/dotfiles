pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Widget overlay (Super+G): whether it's open, on which monitor, which widgets and where.
// Pinned ones stay visible with the overlay closed, each on the monitor where it was last placed or pinned
// (entry.screen); opening the overlay on another monitor doesn't move them.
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

    // Starting position (fraction of the monitor) and whether clicks pass through once pinned
    // As Joe left them on his PC (2560×1440): position in fractions and size measured on a monitor baseHeight
    // tall (OverlayWidget scales it down on shorter monitors), so it looks the same at another resolution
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
        // baseSize: the size comes from defaults (the user didn't change it on this machine)
        return Object.assign({ x: -1, y: -1, width: 0, height: 0, pinned: false, clickthrough: false, fx: 0.5, fy: 0.5 },
            defaults[id], store.widgets[id] ?? {}, { baseSize: !((store.widgets[id]?.width ?? 0) > 0) });
    }
    // Changes happen with the overlay open: the widget now belongs to that monitor
    function update(id, values) {
        if (open && screenName) values = Object.assign({ screen: screenName }, values);
        store.widgets = Object.assign({}, store.widgets, { [id]: Object.assign({}, store.widgets[id] ?? {}, values) });
    }
    function toggleWidget(id) { store.opened = isOpen(id) ? opened.filter(w => w !== id) : opened.concat([id]); }
    function closeWidget(id) { store.opened = opened.filter(w => w !== id); }

    // Monitor of a pinned widget (ones saved before this, without `screen`: the main one)
    function screenOf(id) { return entry(id).screen || Screens.mainName; }
    function pinnedOn(name) { return opened.filter(id => entry(id).pinned && screenOf(id) === name); }
    // What takes clicks with the overlay closed (pinned widgets without "click through"): the window mask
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
