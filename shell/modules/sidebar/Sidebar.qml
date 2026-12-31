import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Right sidebar (Super+N, or a click on the bar's states/notifications): the bar turns down the screen edge as a rail with
// the controls, and then the panel of content comes out from behind it. Both solid: with a translucent background and blur, what
// showed through over an app was the wallpaper. A click outside or Esc closes it.
Scope {
    FocusedScreen { id: fs; shown: GlobalState.sidebarOpen }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            readonly property bool open: GlobalState.sidebarOpen && firstFrame.done
            FirstFrame { id: firstFrame }
            readonly property bool floating: Config.options.bar.style === "floating"
            readonly property int gap: Theme.s(10)
            readonly property int pad: Theme.s(18)
            readonly property real tooltipSide: rail.x      // ToolTipLabel: the rail's go to its left
            property string page: ""
            property string from: ""       // page that opened this one: back returns to it
            function show(p) { from = ""; page = page === p ? "" : p; }
            function openPage(p) { from = page; page = p; }
            function back() { page = from; from = ""; }
            screen: fs.screen
            // Fixed height: resizing the window with the panel makes Hyprland scale the image. The mask leaves clicks on the panel
            anchors { top: true; right: true; bottom: true }
            implicitWidth: rail.width + gap * 3 + Theme.s(400)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "shell:sidebar"
            WlrLayershell.keyboardFocus: GlobalState.sidebarOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"
            margins.top: Theme.s(Config.options.bar.height) + (floating ? Theme.s(12) : 0)
            // Resting places, not the moving ones: the compositor would get a new region on every frame
            mask: Region {
                x: rail.x; y: rail.y; width: rail.width; height: rail.height
                Region { x: panel.x; y: panel.y; width: panel.width; height: panel.height }
            }

            HyprlandFocusGrab {
                windows: [win, ...GlobalState.grabWindows]
                active: GlobalState.sidebarOpen
                onCleared: GlobalState.sidebarOpen = false
            }

            // How far out each one is. The panel hangs from the rail (its position and its cut follow the rail's), so while both
            // move there's never a gap between them
            property real railOut: Theme.reduceMotion ? 0 : railTravel
            property real panelOut: Theme.reduceMotion ? 0 : panel.width + gap
            // Opening: the rail, and halfway through, the panel. Closing: the other way around
            readonly property int overlap: Math.round(Theme.durFast * 0.8)
            onOpenChanged: {
                if (Theme.reduceMotion) return;
                opening.stop(); closing.stop();
                (open ? opening : closing).start();
            }
            ParallelAnimation {
                id: opening
                NumberAnimation { target: win; property: "railOut"; to: 0; duration: Theme.durNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
                SequentialAnimation {
                    PauseAnimation { duration: win.overlap }
                    NumberAnimation { target: win; property: "panelOut"; to: 0; duration: Theme.durSlow; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
                }
            }
            ParallelAnimation {
                id: closing
                NumberAnimation { target: win; property: "panelOut"; to: panel.width + win.gap; duration: Theme.durNormal; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel }
                SequentialAnimation {
                    PauseAnimation { duration: Theme.durNormal - win.overlap }
                    NumberAnimation { target: win; property: "railOut"; to: win.railTravel; duration: Theme.durFast; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel }
                }
            }
            readonly property int railTravel: win.width - rail.x + Theme.s(14)      // with its concave corner

            Item {
                id: piece
                anchors.fill: parent
                opacity: win.open || !Theme.reduceMotion ? 1 : 0
                focus: win.open
                Keys.onEscapePressed: { if (win.page) win.back(); else GlobalState.sidebarOpen = false; }

                Rectangle {
                    id: rail
                    transform: Translate { x: win.railOut }
                    x: win.width - width - (win.floating ? win.gap : 0)
                    width: controls.implicitWidth
                    height: parent.height - (win.floating ? win.gap : 0)
                    color: Theme.bg
                    radius: win.floating ? panel.radius : 0
                    border.width: win.floating ? 1 : 0
                    border.color: Theme.line
                    InvertedCorner { visible: !win.floating; anchors.right: parent.left; size: Theme.s(14); color: rail.color; mirrored: true }
                    Rail { id: controls; anchors.fill: parent; page: win.page; onPageRequested: p => win.show(p) }
                }
                // Ends at the rail, so the panel comes out from behind it
                Item {
                    width: rail.x + win.railOut; height: parent.height
                    clip: true
                    Rectangle {
                        id: panel
                        transform: Translate { x: win.panelOut + win.railOut }
                        x: rail.x - win.gap - width; y: win.floating ? 0 : win.gap
                        width: Theme.s(400)
                        height: side.implicitHeight + win.pad * 2
                        Behavior on height { enabled: win.open && !side.resizing && !Theme.reduceMotion; Anim { duration: Theme.ms(300) } }
                        color: Theme.bg
                        radius: Math.round(Theme.radiusWindow * 1.6)
                        border.width: 1; border.color: Theme.line
                        SidePanel {
                            id: side
                            x: win.pad; y: win.pad
                            width: parent.width - win.pad * 2; height: parent.height - win.pad * 2
                            maxHeight: win.height - panel.y - win.gap - win.pad * 2
                            page: win.page
                            active: win.open
                            onPageRequested: p => { if (p) win.openPage(p); else win.back(); }
                        }
                    }
                }
            }
        }
    }
}
