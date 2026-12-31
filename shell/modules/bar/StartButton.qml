import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Start button (configurable icon). Click: active window menu.
BarButton {
    id: root
    implicitWidth: Theme.s(32)
    active: menu.open

    property var screen
    // Window the menu acts on: the active one when it opens, only if it's on this monitor's visible
    // workspace (on an empty desktop Hyprland still reports the last focused window)
    property var target: null
    function currentWindow() {
        const w = Hyprland.activeToplevel;
        const ws = Hyprland.monitorFor(screen)?.activeWorkspace?.id;
        return w && w.workspace?.id === ws ? w : null;
    }

    function act(dispatch) {
        menu.open = false;
        if (!target) return;
        const addr = target.address.startsWith("0x") ? target.address : "0x" + target.address;
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addr}" })`);
        Hyprland.dispatch(dispatch);
    }

    StartIcon {
        scale: menu.open ? 0.88 : 1
        Behavior on scale { Anim {} }
    }

    // What each click does (Settings → Bar → Start button). "overview" (old configs) opens search, which starts with the workspaces.
    function run(action) {
        if (action === "menu") { target = currentWindow(); menu.open = !menu.open; }
        else if (action === "launcher" || action === "overview") Search.toggle("");
        else if (action === "sidebar") GlobalState.sidebarOpen = !GlobalState.sidebarOpen;
    }
    onClicked: m => run(m.button === Qt.RightButton ? Config.options.bar.startRight : Config.options.bar.startLeft)

    BarPopup {
        id: menu
        anchorItem: root
        lazyContent: Component {
            Column {
                spacing: Theme.s(2)
                Item {
                    width: Theme.s(240)
                    height: Theme.s(34)
                    AppIcon {
                        id: headIcon
                        x: Theme.s(10)
                        anchors.verticalCenter: parent.verticalCenter
                        source: root.target ? AppIcons.forApp(AppIcons.appIdOf(root.target)) : ""
                        fallback: root.target ? "select_window" : "desktop_windows"
                        tint: Theme.primary
                    }
                    Label {
                        anchors.left: headIcon.right
                        anchors.leftMargin: Theme.s(8)
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.s(10)
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.target ? (AppIcons.nameFor(AppIcons.appIdOf(root.target)) || root.target.title || "Window") : "Desktop · no window"
                        color: Theme.textHi
                        font.weight: Font.Medium
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Theme.s(1); color: Theme.line }
                }
                MenuItem { icon: "open_in_full"; text: "Maximize"; shortcut: "Super D"; enabled: !!root.target
                    onTriggered: root.act(`hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })`) }
                MenuItem { icon: "minimize"; text: "Minimize"; shortcut: "Super H"; enabled: !!root.target
                    onTriggered: { menu.open = false; Minimized.minimize(root.target); } }
                MenuItem { icon: "close"; text: "Close"; shortcut: "Super Q"; danger: true; enabled: !!root.target
                    onTriggered: root.act(`hl.dsp.window.close()`) }
            }
        }
    }
}
