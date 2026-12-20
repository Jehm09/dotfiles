pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.services

// Imágenes y GIFs sueltos en el escritorio (Settings → Background → Desktop images). Se arrastran con el
// mouse y la rueda les cambia el tamaño; la posición queda guardada por monitor. Los GIF se pausan
// mientras hay ventanas en el workspace (el escritorio queda tapado).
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

    // Por id: así mover o agrandar una imagen no recrea las demás (ni reinicia el GIF)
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
            // Sin posición guardada: centrada. Arrastrar rompe el enlace; se rehace si cambia lo guardado (Reset)
            function placedX() { return savedPos ? Math.min(savedPos[0], root.width - width) : (root.width - width) / 2; }
            function placedY() { return savedPos ? Math.min(savedPos[1], root.height - height) : (root.height - height) / 2; }
            x: placedX()
            y: placedY()
            onSavedPosChanged: { x = Qt.binding(placedX); y = Qt.binding(placedY); }
            // Rutas locales: solo si el archivo sigue existiendo
            FileCheck { id: file; path: (img.entry.path ?? "").startsWith("/") ? img.entry.path : "" }
            source: { const p = img.entry.path ?? ""; return !p ? "" : p.startsWith("/") ? (file.exists ? "file://" + p : "") : p; }
            playing: root.desktopClear || !(root.cfg.pauseImagesBehindWindows ?? true)
            opacity: (entry.opacity ?? 1) * (status === AnimatedImage.Ready ? 1 : 0)
            Behavior on opacity { NumberAnimation { duration: 400 } }
            asynchronous: true
            // Sin caché de cuadros: con caché Qt guarda TODOS los cuadros decodificados (un GIF 1080p de 3700
            // cuadros son ~30 GB). Así solo vive el cuadro actual
            cache: false
            smooth: true
            mipmap: true

            MouseArea {
                property bool dragged: false
                preventStealing: true   // el arrastre sigue aunque el mouse se salga en vertical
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
