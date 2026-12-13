//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Pantalla de inicio (greetd) igual al bloqueo: el fondo desenfocado y el reloj los dibuja Background y las barras
// con la contraseña son las de LockSurface; LockContext en greeterMode autentica contra greetd.
// La lanza /etc/greetd/hyprland-greeter-config.lua como usuario `greeter`, con XDG_CONFIG_HOME/XDG_STATE_HOME en
// /var/lib/greeter/shared (scripts/greeter/sync-greeter.sh copia ahí config, colores y fondos).
// Fuera de greetd es una vista previa: Enter la cierra.

import "modules/common"
import "services"

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Greetd
import qs
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.modules.ii.background
import qs.modules.ii.lock

ShellRoot {
    id: root

    // Primero el estado "bloqueado" y luego el fondo, para que Background arranque ya en la capa Overlay sin animar;
    // las barras se cargan después para quedar encima.
    property bool backgroundReady: false
    property bool surfacesReady: false

    Component.onCompleted: {
        Config.blockWrites = true;
        GlobalStates.greeterMode = true;
        GlobalStates.screenLocked = true;
        MaterialThemeLoader.reapplyTheme();
        Wallpapers.load();
        root.backgroundReady = true;
        surfacesTimer.start();
    }

    // Vista previa (fuera de greetd): se cierra sola por si algo impide escribir.
    Timer {
        running: !Greetd.available
        interval: 60000
        onTriggered: Qt.quit()
    }

    Timer {
        id: surfacesTimer
        interval: 300
        onTriggered: root.surfacesReady = true
    }

    LockContext {
        id: greeterContext
        onUnlocked: targetAction => {
            if (targetAction == LockContext.ActionEnum.Poweroff) Session.poweroff();
            else if (targetAction == LockContext.ActionEnum.Reboot) Session.reboot();
        }
    }

    LazyLoader {
        active: Config.ready && root.backgroundReady
        component: Background {}
    }

    // Pantalla principal: la que indica el Lua del greeter (GREETER_MAIN); si no, la primera.
    readonly property string mainName: Quickshell.env("GREETER_MAIN") ?? ""
    readonly property ShellScreen mainScreen: Quickshell.screens.find(s => s.name === root.mainName) ?? Quickshell.screens[0]

    LazyLoader {
        active: Config.ready && root.surfacesReady
        component: Variants {
            model: Quickshell.screens
            delegate: PanelWindow {
                id: greeterWindow
                required property ShellScreen modelData
                readonly property bool isMain: modelData === root.mainScreen
                screen: modelData
                color: "transparent"
                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.namespace: "quickshell:greeter"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: isMain ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

                // Salida de emergencia: sale con error y el Lua del greeter cae a sysc-greet.
                Shortcut {
                    sequence: "Ctrl+Shift+Escape"
                    context: Qt.ApplicationShortcut
                    onActivated: Qt.exit(1)
                }

                LockSurface {
                    anchors.fill: parent
                    context: greeterContext
                    active: greeterWindow.isMain
                }
            }
        }
    }
}
