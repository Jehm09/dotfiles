import QtQuick
import Quickshell
import qs.common

// Monitor for a panel that shows up "where the focus is" (search, sidebar, OSD…). Fixed when it opens and
// unchanged while the panel exists: changing `screen` on a live window makes Quickshell recreate
// it and crash (ProxyWindowBase::completeWindow when the focused monitor changes).
//
//   FocusedScreen { id: fs; shown: Search.open }
//   LazyLoader { active: fs.alive; PanelWindow { screen: fs.screen … } }
//
// `alive` stays true `closeDelay` ms after closing, for the exit animation. With `keep`, the window stays
// created (hidden) while focus doesn't change monitors: reopening it doesn't rebuild it from scratch.
Scope {
    id: root
    property bool shown: false
    property bool keep: false
    property int closeDelay: Math.round(450 * Math.max(1, Theme.motion))      // slower panels need longer to leave
    property ShellScreen screen: null
    property bool alive: false

    onShownChanged: {
        if (shown) {
            hide.stop();
            if (!alive) screen = Screens.focused;
            alive = true;
        } else hide.restart();
    }
    // Still open but asked from another monitor: closes here and is created there
    function reopen() { alive = false; screen = Screens.focused; alive = shown; }
    // Its exit animation is over: no need to wait for closeDelay
    function drop() { if (!shown) { hide.stop(); alive = false; } }
    Timer { id: hide; interval: root.closeDelay; onTriggered: if (!root.shown && !(root.keep && root.screen === Screens.focused)) root.alive = false }
    // Closed and focus moved to another monitor: drop it, next time it's created on the new one
    Connections {
        target: Screens
        enabled: root.keep
        function onFocusedChanged() { if (!root.shown && root.alive && !hide.running && Screens.focused !== root.screen) root.alive = false; }
    }
}
