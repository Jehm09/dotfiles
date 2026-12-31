pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Game bar (Super+G) and the pieces on top of everything. Esc or a click on the background closes it; pinned pieces
// stay visible on their monitor. One window per monitor, created only while needed (it never changes `screen`):
// `editing` on the monitor where it was opened; on the others, only their pinned pieces.
Scope {
    id: root

    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property bool editing: OverlayState.open && OverlayState.screenName === modelData.name
            readonly property var pieces: OverlayState.piecesOn(modelData.name, editing)
            readonly property bool wanted: editing || pieces.length > 0
            // Stays a moment after closing, for the fade out
            property bool alive: false
            onWantedChanged: if (wanted) { linger.stop(); alive = true; } else linger.restart()
            property bool barAlive: false
            onEditingChanged: if (editing) { barLinger.stop(); barAlive = true; } else barLinger.restart()
            Timer { id: linger; interval: Theme.ms(200) + 50; onTriggered: perScreen.alive = perScreen.wanted }
            Timer { id: barLinger; interval: Theme.ms(200) + 50; onTriggered: perScreen.barAlive = perScreen.editing }

            LazyLoader {
                active: perScreen.alive
                PanelWindow {
                    id: win
                    screen: perScreen.modelData
                    anchors { top: true; bottom: true; left: true; right: true }
                    exclusionMode: ExclusionMode.Ignore
                    color: "transparent"
                    WlrLayershell.layer: WlrLayer.Overlay
                    WlrLayershell.namespace: "shell:overlay"
                    readonly property bool editing: perScreen.editing
                    // This window's pinned pieces that take clicks (the list covers every monitor)
                    readonly property var clickableHere: OverlayState.clickable.filter(i => {
                        for (let p = i; p; p = p.parent) if (p === content) return true;
                        return false;
                    })
                    WlrLayershell.keyboardFocus: editing ? WlrKeyboardFocus.Exclusive
                        : clickableHere.length > 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

                    // Open: the whole screen. Closed: only the pinned pieces that take clicks
                    Component { id: regionC; Region {} }
                    mask: Region {
                        item: win.editing ? content : null
                        regions: win.clickableHere.map(i => regionC.createObject(win, { item: i }))
                    }

                    HyprlandFocusGrab {
                        id: grab
                        windows: [win]
                        onCleared: if (!active) OverlayState.open = false
                    }
                    Timer { id: grabLater; interval: 150; onTriggered: grab.active = win.editing }
                    onEditingChanged: { grab.active = false; grabLater.restart(); }
                    Component.onCompleted: grabLater.restart()

                    Item {
                        id: content
                        anchors.fill: parent
                        focus: true
                        Keys.onEscapePressed: OverlayState.open = false
                        Keys.onLeftPressed: barLoader.item?.step(-1)
                        Keys.onRightPressed: barLoader.item?.step(1)

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(0, 0, 0, 0.45)
                            opacity: win.editing && Config.options.overlay.darken ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
                        }
                        MouseArea { anchors.fill: parent; enabled: win.editing; onClicked: OverlayState.open = false }

                        Item {
                            id: canvas
                            anchors.fill: parent
                            // Read and written by the pieces (they're direct children)
                            readonly property bool editing: win.editing
                            property string selected: ""
                            property real guideX: -1
                            property real guideY: -1
                            onEditingChanged: selected = ""

                            Repeater {
                                model: ScriptModel { values: perScreen.pieces.map(id => ({ widget: id })); objectProp: "widget" }
                                Piece { required property var modelData; widget: modelData.widget }
                            }
                            // Where a dragged piece snaps
                            Rectangle { visible: canvas.guideX >= 0; x: canvas.guideX; width: 1; height: parent.height; color: Theme.primary }
                            Rectangle { visible: canvas.guideY >= 0; y: canvas.guideY; width: parent.width; height: 1; color: Theme.primary }
                        }

                        FirstFrame { id: firstFrame }
                        Loader {
                            id: barLoader
                            active: perScreen.barAlive
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.s(28) }
                            z: 1
                            sourceComponent: GameBar { open: win.editing && firstFrame.done; maxPanelHeight: win.height * 0.75 }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "overlay"
        function toggle(): void { OverlayState.toggleOpen(); }
        function close(): void { OverlayState.open = false; }
        // resources | recorder | volumeMixer | fpsLimiter | notes | screen
        function panel(id: string): void { OverlayState.panel = id; }
    }
    GlobalShortcut { name: "overlayToggle"; description: "Toggle the game bar"; onPressed: OverlayState.toggleOpen() }
}
