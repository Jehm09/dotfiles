//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
// Login screen (greetd) identical to the lock: uses the same LockSurface, but authenticates against greetd.
// Launched by /etc/greetd/hyprland-greeter-config.lua as the `greeter` user when Settings → Lock screen →
// Login screen = Shell, with XDG_CONFIG_HOME/XDG_STATE_HOME in /var/lib/greeter/shared (where
// scripts/greeter/sync-greeter.sh leaves the config, colors and wallpapers). Outside greetd it's a preview.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Greetd
import qs.common
import qs.services
import qs.modules.lock

ShellRoot {
    id: root

    // Same as what Lock.qml gives LockSurface
    QtObject {
        id: greeter
        readonly property string user: IiConfig.data?.lock?.login?.user || Quickshell.env("GREETER_USER") || ""
        property string text: ""
        property bool busy: false
        property bool failed: false
        property int failCount: 0
        readonly property bool fingerprintReady: false
        signal refocus()

        function tryUnlock() {
            if (busy || text.length === 0) return;
            if (!Greetd.available) { Qt.quit(); return; }   // vista previa
            busy = true;
            if (Greetd.state !== GreetdState.Inactive) Greetd.cancelSession();
            Greetd.createSession(user);
        }
        function fail() {
            busy = false;
            text = "";
            failed = true;
            failCount++;
        }
        onTextChanged: if (text.length > 0) failed = false
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) Greetd.respond(greeter.text);
        }
        function onAuthFailure(message) { greeter.fail(); }
        function onError(error) { console.warn("greeter: greetd:", error); greeter.fail(); }
        function onReadyToLaunch() { Greetd.launch(["/usr/bin/start-hyprland"]); }
        function onLaunched() { Qt.quit(); }
    }

    // Preview (outside greetd): closes by itself
    Timer { running: !Greetd.available; interval: 60000; onTriggered: Qt.quit() }

    // Monitor with the password field: the one set by the greeter Lua (GREETER_MAIN); otherwise the first
    readonly property ShellScreen mainScreen: Quickshell.screens.find(s => s.name === Quickshell.env("GREETER_MAIN")) ?? Quickshell.screens[0]

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property ShellScreen modelData
            readonly property bool isMain: modelData === root.mainScreen
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:greeter"
            WlrLayershell.keyboardFocus: isMain ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: Theme.bg

            // Emergency exit: exits with an error and the greeter Lua falls back to sysc-greet
            Shortcut { sequence: "Ctrl+Shift+Escape"; context: Qt.ApplicationShortcut; onActivated: Qt.exit(1) }

            LockSurface {
                anchors.fill: parent
                lock: greeter
                screen: win.modelData
                focus: win.isMain
            }
        }
    }
}
