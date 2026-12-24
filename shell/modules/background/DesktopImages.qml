pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.services

// Loose images and GIFs on the desktop (Settings → Background → Desktop images). Drag them with the
// mouse and the wheel resizes them; the position is saved per monitor. GIFs pause
// while the workspace has windows (the desktop is covered).
Item {
    id: root
    property string screenName: ""
    readonly property var cfg: Config.options.background
    readonly property HyprlandMonitor monitor: Hyprland.monitors.values.find(m => m.name === screenName) ?? null
    readonly property bool desktopClear: {
        const ws = monitor?.activeWorkspace?.id;
        return !Hyprland.toplevels.values.some(t => t.workspace?.id === ws);
    }

    function update(id, changes) {
        cfg.images = cfg.images.map(i => i.id === id ? Object.assign({}, i, changes) : i);
    }

    // By id: so moving or resizing one image doesn't recreate the others (or restart the GIF)
    Repeater {
        model: ScriptModel {
            values: !root.cfg.showImages ? [] : root.cfg.images.filter(i => i.screen === "all" || root.screenName === (i.screen || Screens.mainName)).map(i => i.id)
        }
        AnimatedImage {
            id: img
            required property string modelData
            readonly property var entry: root.cfg.images.find(i => i.id === modelData) ?? ({})
            readonly property var savedPos: entry.positions?.[root.screenName] ?? null
            readonly property real zoom: entry.scale ?? 1
            width: implicitWidth * zoom
            height: implicitHeight * zoom
            // Without a saved position: centered. Dragging breaks the binding; it's rebuilt if the saved value changes (Reset)
            function placedX() { return savedPos ? Math.min(savedPos[0], root.width - width) : (root.width - width) / 2; }
            function placedY() { return savedPos ? Math.min(savedPos[1], root.height - height) : (root.height - height) / 2; }
            x: placedX()
            y: placedY()
            onSavedPosChanged: { x = Qt.binding(placedX); y = Qt.binding(placedY); }
            // Local paths: only if the file still exists
            FileCheck { id: file; path: (img.entry.path ?? "").startsWith("/") ? img.entry.path : "" }
            source: { const p = img.entry.path ?? ""; return !p ? "" : p.startsWith("/") ? (file.exists ? "file://" + p : "") : p; }
            playing: root.desktopClear || !(root.cfg.pauseImagesBehindWindows ?? true)
            opacity: (entry.opacity ?? 1) * (status === AnimatedImage.Ready ? 1 : 0)
            Behavior on opacity { NumberAnimation { duration: 400 } }
            asynchronous: true
            // No frame cache: with cache Qt keeps ALL decoded frames (a 1080p GIF with 3700
            // frames is ~30 GB). This way only the current frame lives
            cache: false
            smooth: true
            mipmap: true

            MouseArea {
                property bool dragged: false
                preventStealing: true   // dragging continues even if the mouse leaves vertically
                anchors.fill: parent
                cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                drag.target: img
                drag.threshold: Theme.s(4)
                drag.minimumX: 0; drag.minimumY: 0
                drag.maximumX: root.width - img.width
                drag.maximumY: root.height - img.height
                drag.onActiveChanged: if (drag.active) dragged = true
                onReleased: {
                    if (!dragged) return;
                    dragged = false;
                    root.update(img.modelData, { positions: Object.assign({}, img.entry.positions, { [root.screenName]: [Math.round(img.x), Math.round(img.y)] }) });
                }
                onWheel: e => root.update(img.modelData, { scale: Math.round(Math.max(0.1, Math.min(5, img.zoom + (e.angleDelta.y > 0 ? 0.05 : -0.05))) * 100) / 100 })
            }
        }
    }
}
