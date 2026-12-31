pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// The monitor's workspaces (the same N the bar shows) with a preview of each window.
// Click on a window focuses it; click on a workspace background goes there; dragging a window to
// another workspace moves it there.
Row {
    id: root
    property ShellScreen screen
    signal done()

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property var mon: monitor?.lastIpcObject ?? ({})
    readonly property int shown: Config.options.bar.workspacesShown
    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    readonly property int base: Math.floor((activeId - 1) / shown) * shown
    // Logical monitor size (what window coordinates are measured in)
    readonly property bool rotated: (mon.transform ?? 0) % 2 === 1
    readonly property real monW: (rotated ? mon.height : mon.width) / (mon.scale || 1) || screen?.width || 1920
    readonly property real monH: (rotated ? mon.width : mon.height) / (mon.scale || 1) || screen?.height || 1080
    readonly property real tileW: Theme.s(250)
    readonly property real tileH: tileW * monH / monW
    readonly property real k: tileW / monW
    readonly property string wallpaper: IiConfig.displayFor(screen?.name ?? "")
    property int dropTarget: -1
    // Windows seen before start with their last picture (WindowPreviews) and are captured again when the entrance
    // animation ends: requesting all on open took frames from the compositor. New ones are captured right away
    property bool capture: false
    Timer { running: true; interval: Theme.ms(300) + 20; onTriggered: root.capture = true }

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
                        Image {
                            id: lastPicture
                            anchors.fill: parent
                            anchors.margins: 1
                            source: WindowPreviews.urlFor(win.modelData.address)
                        }
                        ScreencopyView {
                            id: view
                            anchors.fill: parent
                            anchors.margins: 1
                            readonly property bool known: lastPicture.status === Image.Ready
                            captureSource: root.capture || !known ? win.modelData.wayland : null
                            live: false
                            opacity: hasContent ? 1 : 0
                            Behavior on opacity { enabled: view.known; NumberAnimation { duration: Theme.ms(180) } }
                            onHasContentChanged: if (hasContent) keep.start()
                        }
                        // Once it's drawn, its small copy is kept for the next time
                        Timer {
                            id: keep
                            interval: 400
                            onTriggered: {
                                const address = win.modelData.address, ratio = root.screen?.devicePixelRatio ?? 1;
                                view.grabToImage(r => WindowPreviews.store(address, r), Qt.size(Math.ceil(view.width * ratio), Math.ceil(view.height * ratio)));
                            }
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
                        preventStealing: true   // dragging continues even if the mouse leaves vertically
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
