pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Game bar (Super+G): whether it's open, on which monitor, which panel shows above it and the pieces on screen.
// Loose pieces (crosshair, stats, image) show with the bar open; panels (sound, notes…) live in the bar and become
// a piece when pinned. Pinned pieces stay with the bar closed, each on the monitor where it was last placed
// (entry.screen); opening the bar on another monitor doesn't move them.
Singleton {
    id: root
    property bool open: false
    property string screenName: ""
    property string panel: ""       // panel open above the bar ("" = none); remembered until the shell restarts

    readonly property var catalog: [
        { id: "crosshair", icon: "point_scan", title: "Crosshair", loose: true },
        { id: "stats", icon: "monitoring", title: "Stats", loose: true },
        { id: "floatingImage", icon: "imagesmode", title: "Image", loose: true },
        { id: "resources", icon: "browse_activity", title: "Performance" },
        { id: "recorder", icon: "screen_record", title: "Capture" },
        { id: "volumeMixer", icon: "volume_up", title: "Sound" },
        { id: "fpsLimiter", icon: "speed", title: "FPS limit" },
        { id: "notes", icon: "note_stack", title: "Notes" }
    ]
    function info(id) { return catalog.find(w => w.id === id) ?? { id: id, icon: "widgets", title: id }; }
    function togglePanel(id) { panel = panel === id ? "" : id; }

    // Starting place: fraction of the free space of the monitor (0 = left/top, 1 = right/bottom)
    readonly property var defaults: ({
        crosshair: { fx: 0.5, fy: 0.5 },
        stats: { fx: 0, fy: 0 },
        floatingImage: { fx: 1, fy: 1 },
        resources: { fx: 0, fy: 0.12, clickthrough: true },
        volumeMixer: { fx: 0, fy: 0.75 },
        recorder: { fx: 1, fy: 0 },
        fpsLimiter: { fx: 1, fy: 0.22 },
        notes: { fx: 1, fy: 0.45, clickthrough: true }
    })
    readonly property var opened: Array.from(store.opened)
    // px, py: top left corner of the piece on its monitor (-1 = starting place)
    function entry(id) {
        return Object.assign({ px: -1, py: -1, width: 0, pinned: false, clickthrough: false, fx: 0.5, fy: 0.5 },
            defaults[id], store.widgets[id] ?? {});
    }
    // Changes happen with the bar open: the piece now belongs to that monitor
    function update(id, values) {
        if (open && screenName) values = Object.assign({ screen: screenName }, values);
        store.widgets = Object.assign({}, store.widgets, { [id]: Object.assign({}, store.widgets[id] ?? {}, values) });
    }
    function isOn(id) { return opened.includes(id) && ((info(id).loose ?? false) || entry(id).pinned); }
    function remove(id) { store.opened = opened.filter(w => w !== id); }
    function toggle(id) {
        if (isOn(id)) { remove(id); return; }
        // The image starts showing only with the bar open; the rest stays while playing
        update(id, { pinned: id !== "floatingImage" });
        if (!opened.includes(id)) store.opened = opened.concat([id]);
    }
    function togglePinned(id) {
        if (entry(id).pinned && !info(id).loose) remove(id);
        else update(id, { pinned: !entry(id).pinned });
    }

    // Monitor of a pinned piece (ones saved without `screen`: the main one)
    function screenOf(id) { return entry(id).screen || Screens.mainName; }
    function piecesOn(name, editing) {
        return opened.filter(id => isOn(id) && (entry(id).pinned ? screenOf(id) === name : editing));
    }
    // What takes clicks with the bar closed (pinned pieces without "click through"): the window mask
    property var clickable: []
    function setClickable(item, on) {
        const others = clickable.filter(i => i !== item);
        clickable = on ? others.concat([item]) : others;
    }

    signal requestCenter(string id)

    function toggleOpen() {
        if (open) { open = false; return; }
        screenName = Screens.focused?.name ?? screenName;
        open = true;
    }

    Timer { id: saveLater; interval: 100; onTriggered: storeFile.writeAdapter() }
    FileView {
        id: storeFile
        path: Paths.shellState + "/overlay.json"
        // Not watched (only the shell writes it) and saved once per group of changes: with two writes in a row, finishing
        // the first one put its older state back into the adapter
        blockWrites: true
        onAdapterUpdated: saveLater.restart()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: store
            property list<string> opened: ["crosshair", "floatingImage"]
            // { id: { px, py, width, pinned, clickthrough, screen } }
            property var widgets: ({})
        }
    }
}
