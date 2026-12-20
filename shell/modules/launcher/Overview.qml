pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Workspaces del monitor (los mismos N que muestra la barra) con vista previa de cada ventana.
// Clic en una ventana la enfoca; clic en el fondo de un workspace va a él; arrastrar una ventana a
// otro workspace la mueve ahí.
Row {
    id: root
    property ShellScreen screen
    signal done()

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property var mon: monitor?.lastIpcObject ?? ({})
    readonly property int shown: Config.options.bar.workspacesShown
    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    readonly property int base: Math.floor((activeId - 1) / shown) * shown
    // Tamaño lógico del monitor (lo que miden las coordenadas de las ventanas)
    readonly property bool rotated: (mon.transform ?? 0) % 2 === 1
    readonly property real monW: (rotated ? mon.height : mon.width) / (mon.scale || 1) || screen?.width || 1920
    readonly property real monH: (rotated ? mon.width : mon.height) / (mon.scale || 1) || screen?.height || 1080
    readonly property real tileW: Theme.s(250)
    readonly property real tileH: tileW * monH / monW
    readonly property real k: tileW / monW
    readonly property string wallpaper: IiConfig.wallpaperFor(screen?.name ?? "")
    property int dropTarget: -1
    // Las capturas se piden cuando termina la animación de entrada: pedirlas todas al abrir le quitaba
    // cuadros al compositor justo mientras el launcher aparecía
    property bool capture: false
    Timer { running: true; interval: 320; onTriggered: root.capture = true }

    spacing: Theme.s(10)

    function addr(t) { return t.address.startsWith("0x") ? t.address : "0x" + t.address; }

    Repeater {
        model: root.shown
        delegate: Rectangle {
            id: tile
            required property int index
            readonly property int wsId: root.base + index + 1
            readonly property bool isActive: wsId === root.activeId
            width: root.tileW
            height: root.tileH
            radius: Theme.radiusCard
            color: Theme.layer1
            clip: true
            border.width: isActive || root.dropTarget === index ? Theme.s(2) : 1
            border.color: root.dropTarget === index ? Theme.tertiary : isActive ? Theme.primary : Theme.line

            Image {
                anchors.fill: parent
                source: root.wallpaper ? "file://" + root.wallpaper : ""
                sourceSize: Qt.size(root.tileW, root.tileH)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: 0.35
            }
            Label {
                anchors { left: parent.left; bottom: parent.bottom; margins: Theme.s(8) }
                text: tile.wsId
                color: tile.isActive ? Theme.primary : Theme.textDim
                font.pixelSize: Theme.s(13)
                font.weight: Font.DemiBold
            }
            MouseArea {
                anchors.fill: parent
                onClicked: Search.closeThen(`hl.dsp.focus({ workspace = ${tile.wsId} })`)
            }

            Repeater {
                model: Hyprland.toplevels.values.filter(t => t.workspace?.id === tile.wsId)
                delegate: Item {
                    id: win
                    required property HyprlandToplevel modelData
                    readonly property var ipc: modelData.lastIpcObject ?? ({})
                    readonly property real homeX: ((ipc.at?.[0] ?? 0) - (root.mon.x ?? 0)) * root.k
                    readonly property real homeY: ((ipc.at?.[1] ?? 0) - (root.mon.y ?? 0)) * root.k
                    x: homeX; y: homeY
                    width: Math.max(Theme.s(16), (ipc.size?.[0] ?? 0) * root.k)
                    height: Math.max(Theme.s(16), (ipc.size?.[1] ?? 0) * root.k)
                    z: drag.drag.active ? 100 : (ipc.floating ? 2 : 1)
                    readonly property string appId: AppIcons.appIdOf(modelData)

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusSmall
                        color: Theme.layer3
                        border.width: 1
                        border.color: drag.containsMouse ? Theme.primary : Theme.outlineDim
                        clip: true
                        ScreencopyView {
                            anchors.fill: parent
                            anchors.margins: 1
                            captureSource: root.capture ? win.modelData.wayland : null
                            live: false
                            opacity: hasContent ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 180 } }
                        }
                    }
                    AppIcon {
                        anchors.centerIn: parent
                        size: Math.min(Theme.s(32), parent.width * 0.5, parent.height * 0.5)
                        source: AppIcons.forApp(win.appId)
                        fallback: "select_window"
                    }

                    MouseArea {
                        id: drag
                        preventStealing: true   // el arrastre sigue aunque el mouse se salga en vertical
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        drag.target: win
                        drag.threshold: Theme.s(6)
                        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        onPositionChanged: {
                            if (!drag.active) return;
                            const p = win.mapToItem(root, win.width / 2, win.height / 2);
                            const i = Math.floor(p.x / (root.tileW + root.spacing));
                            root.dropTarget = i >= 0 && i < root.shown && i !== tile.index ? i : -1;
                        }
                        onReleased: {
                            if (root.dropTarget >= 0) {
                                const ws = root.base + root.dropTarget + 1;
                                Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${ws}, follow = false, window = "address:${root.addr(win.modelData)}" })`);
                                Hyprland.refreshToplevels();
                            }
                            root.dropTarget = -1;
                            win.x = Qt.binding(() => win.homeX);
                            win.y = Qt.binding(() => win.homeY);
                        }
                        onClicked: m => {
                            if (m.button === Qt.MiddleButton) {
                                Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${root.addr(win.modelData)}" })`);
                                return;
                            }
                            Search.closeThen(`hl.dsp.focus({ window = "address:${root.addr(win.modelData)}" })`);
                        }
                    }
                }
            }
        }
    }
}
