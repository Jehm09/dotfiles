pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.common.widgets
import qs.services

// Menú de sesión (Ctrl+Alt+Supr o el botón de apagado del sidebar). Flechas/Tab para moverse,
// Enter para elegir, Esc o clic afuera para cerrar.
Scope {
    FocusedScreen { id: fs; shown: GlobalState.sessionOpen }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            // Abierto y ya creado (para que las animaciones de entrada corran al crearse)
            property bool ready: false
            readonly property bool open: GlobalState.sessionOpen && ready
            Component.onCompleted: { ready = true; init(); }
            screen: fs.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:session"
            WlrLayershell.keyboardFocus: GlobalState.sessionOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"

            readonly property var actions: [
                { icon: "lock", label: "Lock", key: "L", run: () => Session.lock() },
                { icon: "dark_mode", label: "Sleep", key: "S", run: () => Session.suspend() },
                { icon: "logout", label: "Log out", key: "O", run: () => Session.logout() },
                { icon: "restart_alt", label: "Restart", key: "R", run: () => Session.reboot() },
                { icon: "power_settings_new", label: "Shut down", key: "P", run: () => Session.poweroff() },
                { icon: "developer_board", label: "Firmware", key: "F", run: () => Session.rebootToFirmware() }
            ]
            property int current: 0

            Connections {
                target: GlobalState
                function onSessionOpenChanged() { if (GlobalState.sessionOpen) win.init(); }
            }

            function init() { current = 0; grid.forceActiveFocus(); }

            function choose(i) {
                GlobalState.sessionOpen = false;
                actions[i].run();
            }

            Rectangle {
                id: veil
                anchors.fill: parent
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.55)
                opacity: win.open ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 220 } }
                MouseArea { anchors.fill: parent; onClicked: GlobalState.sessionOpen = false }
            }

            Column {
                anchors.centerIn: parent
                spacing: Theme.s(22)
                opacity: veil.opacity
                scale: Theme.reduceMotion ? 1 : 0.95 + 0.05 * veil.opacity

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.s(4)
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Session"; color: Theme.textHi; font.pixelSize: Theme.s(24); font.weight: Font.Medium }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Uptime.text; color: Theme.textDim }
                }

                Row {
                    id: grid
                    spacing: Theme.s(12)
                    focus: true
                    Keys.onPressed: e => {
                        const n = win.actions.length;
                        if (e.key === Qt.Key_Escape) GlobalState.sessionOpen = false;
                        else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) win.current = (win.current + 1) % n;
                        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) win.current = (win.current - 1 + n) % n;
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) win.choose(win.current);
                        else {
                            const i = win.actions.findIndex(a => a.key === e.text.toUpperCase());
                            if (i < 0) return;
                            win.choose(i);
                        }
                        e.accepted = true;
                    }

                    Repeater {
                        model: win.actions
                        delegate: Rectangle {
                            id: btn
                            required property var modelData
                            required property int index
                            readonly property bool selected: win.current === index
                            width: Theme.s(118); height: Theme.s(118)
                            radius: Theme.radiusCard
                            color: selected ? Theme.primaryContainer : Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.9)
                            border.width: 1
                            border.color: selected ? Theme.primary : Theme.line
                            scale: area.pressed ? 0.96 : 1
                            Behavior on color { ColorAnim { duration: 140 } }
                            Behavior on scale { Anim { duration: 150 } }
                            Column {
                                anchors.centerIn: parent
                                spacing: Theme.s(10)
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; text: btn.modelData.icon; size: Theme.s(34); fill: btn.selected
                                    color: btn.selected ? Theme.textOnPrimaryContainer : Theme.text }
                                Label { anchors.horizontalCenter: parent.horizontalCenter; text: btn.modelData.label
                                    color: btn.selected ? Theme.textOnPrimaryContainer : Theme.text }
                            }
                            Label {
                                anchors { top: parent.top; right: parent.right; margins: Theme.s(8) }
                                text: btn.modelData.key; color: Theme.textDim; font.pixelSize: Theme.s(11); font.family: Theme.fontMono
                            }
                            MouseArea {
                                id: area
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.current = btn.index
                                onClicked: win.choose(btn.index)
                            }
                        }
                    }
                }
            }
        }
    }
}
