//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
// Pantalla de inicio (greetd) igual al bloqueo: usa la misma LockSurface, pero autentica contra greetd.
// La lanza /etc/greetd/hyprland-greeter-config.lua como usuario `greeter` cuando Settings → Lock screen →
// Login screen = Shell, con XDG_CONFIG_HOME/XDG_STATE_HOME en /var/lib/greeter/shared (ahí deja
// scripts/greeter/sync-greeter.sh la config, los colores y los fondos). Fuera de greetd es una vista previa.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Greetd
import qs.common
import qs.services
import qs.modules.lock

ShellRoot {
    id: root

    // Lo mismo que Lock.qml le da a LockSurface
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

    // Vista previa (fuera de greetd): se cierra sola
    Timer { running: !Greetd.available; interval: 60000; onTriggered: Qt.quit() }

    // Monitor con el campo de contraseña: el que indica el Lua del greeter (GREETER_MAIN); si no, el primero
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

            // Salida de emergencia: sale con error y el Lua del greeter cae a sysc-greet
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
