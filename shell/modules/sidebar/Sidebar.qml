pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.session

// Panels of the bar: each item opens only its own, right below it (date → calendar, network icon → networks, song → player…),
// and the bell or Super+N, the controls with the notifications. A click outside or Esc closes it; a click on another item swaps it.
Scope {
    FocusedScreen { id: fs; shown: GlobalState.panel !== "" }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            readonly property int gap: Theme.s(10)
            readonly property int cardWidth: Theme.s(400)
            readonly property real maxHeight: height - gap * 2
            property string current: ""        // the one built; changes only while hidden
            property real progress: 0
            FirstFrame { id: firstFrame }
            readonly property string wanted: firstFrame.done ? GlobalState.panel : ""
            Component.onCompleted: load()
            onWantedChanged: {
                if (ready()) {
                    closing.stop();
                    if (progress === 0) place();
                    opening.start();
                    return;
                }
                opening.stop();      // also when it hadn't moved yet: it would go on with nothing wanted
                if (progress > 0) closing.start();
                else Qt.callLater(swap);      // it changes `wanted` again
            }
            // Closed before it began to move: `wanted` doesn't change
            Connections { target: GlobalState; function onPanelChanged() { if (!GlobalState.panel && win.progress === 0) Qt.callLater(win.swap); } }
            function ready() { return wanted !== "" && wanted === current && fs.screen === Screens.focused; }
            NumberAnimation { id: opening; target: win; property: "progress"; to: 1; duration: Theme.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
            NumberAnimation { id: closing; target: win; property: "progress"; to: 0; duration: Theme.ms(GlobalState.panel ? 90 : 150); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel
                onFinished: win.swap() }
            function swap() {
                if (!GlobalState.panel) { Qt.callLater(fs.drop); return; }
                if (ready() || (GlobalState.panel === current && !firstFrame.done)) return;
                // Asked from the other monitor: `screen` can't change on a live window, so it's built again there
                if (fs.screen !== Screens.focused) { Qt.callLater(fs.reopen); return; }
                firstFrame.steady = 0; firstFrame.done = false;
                load();
            }
            function load() { current = GlobalState.panel; place(); }
            function place() {
                const middle = ["calendar", "weather"].includes(current) ? screen.width / 2 : screen.width;
                const center = GlobalState.panelX < 0 ? middle : GlobalState.panelX;
                left = Math.round(Math.max(0, Math.min(screen.width - implicitWidth, center - implicitWidth / 2)));
            }
            property int left: 0

            screen: fs.screen
            // Fixed height: resizing the window with its content makes Hyprland scale the image. The mask leaves clicks on the cards
            anchors { top: true; left: true; bottom: true }
            implicitWidth: cardWidth + gap * 2
            margins { left: win.left; top: Theme.s(Config.options.bar.height) + (Config.options.bar.style === "floating" ? Theme.s(6) : 0) }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay      // also over a fullscreen game, for the ones opened with a shortcut
            WlrLayershell.namespace: "shell:sidebar"
            // Exclusive: with OnDemand, moving the mouse over an app after swapping panels took the keyboard away and Esc did nothing.
            // Keyboard and click grab last as long as the window: given again to one already on screen (closed and reopened quickly),
            // Hyprland cleared the grab, which closed the panel, or left it without keyboard
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"
            // The resting place, not the moving one: the compositor would get a new region on every frame
            mask: Region { x: content.x; y: content.y; width: content.width; height: GlobalState.panel ? content.height : 0 }

            Connections { target: Media; function onPlayerChanged() { if (!Media.player && GlobalState.panel === "music") GlobalState.panel = ""; } }

            HyprlandFocusGrab {
                windows: [win, ...GlobalState.grabWindows]
                active: true
                onCleared: GlobalState.panel = ""
            }

            Item {
                anchors.fill: parent
                opacity: Theme.reduceMotion ? win.progress : 1
                focus: true
                Keys.onEscapePressed: GlobalState.panel = ""      // always closes; the arrow of a page goes back
                Loader {
                    id: content
                    x: win.gap + win.cardWidth - width; y: win.gap
                    width: win.current === "session" ? Theme.s(340) : win.cardWidth
                    sourceComponent: ({ "": null, controls: controls, calendar: calendar, weather: weather, session: session })[win.current] ?? (win.current ? page : null)
                }
            }

            Component { id: controls; Controls { progress: win.progress; maxHeight: win.maxHeight } }
            Component {
                id: calendar
                Column {
                    spacing: win.gap
                    PanelCard { z: 1; width: parent.width; progress: win.progress; DayMonth { width: parent.width; height: implicitHeight } }
                    PanelCard { width: parent.width; progress: win.progress; ComingUp { width: parent.width; limit: 4 } }
                }
            }
            Component { id: weather; PanelCard { id: weatherCard; pad: 0; progress: win.progress; WeatherNow { width: weatherCard.width; height: implicitHeight; radius: weatherCard.radius } } }
            Component { id: session; PanelCard { resizes: true; progress: win.progress; SessionPanel { width: parent.width; height: implicitHeight } } }
            Component { id: page; PanelCard { resizes: true; progress: win.progress; PanelPage { width: parent.width; name: win.current; direct: true; maxHeight: win.maxHeight - Theme.s(28) } } }
        }
    }
}
