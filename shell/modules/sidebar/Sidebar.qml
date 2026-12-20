import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Sidebar derecho (Super+N, o clic en los estados/notificaciones de la barra). Entra deslizándose
// desde el borde; clic afuera o Esc lo cierran. Al cerrarse vuelve a su estado inicial.
Scope {
    FocusedScreen { id: fs; shown: GlobalState.sidebarOpen }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            property bool ready: false
            readonly property bool open: GlobalState.sidebarOpen && ready
            Component.onCompleted: ready = true
            screen: fs.screen
            anchors { top: true; right: true; bottom: true }
            implicitWidth: Theme.s(440)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "shell:sidebar"
            WlrLayershell.keyboardFocus: GlobalState.sidebarOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"
            // Debajo de la barra
            margins.top: Theme.s(Config.options.bar.height)

            property string page: ""        // "" | "wifi" | "bluetooth" | "output" | "input"

            Connections {
                target: GlobalState
                function onSidebarOpenChanged() { if (GlobalState.sidebarOpen) resetTimer.stop(); else resetTimer.restart(); }
            }
            Timer { id: resetTimer; interval: 400; onTriggered: { win.page = ""; notifCenter.resetTabs(); calendar.reset(); } }

            HyprlandFocusGrab {
                windows: [win, ...GlobalState.grabWindows]
                active: GlobalState.sidebarOpen
                onCleared: GlobalState.sidebarOpen = false
            }

            Rectangle {
                id: panel
                y: Theme.s(8)
                width: parent.width - Theme.s(8)
                height: parent.height - Theme.s(16)
                x: win.open || Theme.reduceMotion ? 0 : parent.width + Theme.s(10)
                Behavior on x { Anim { duration: win.open ? 380 : 260; easing.bezierCurve: win.open ? Theme.curveDecel : Theme.curveAccel } }
                opacity: win.open || !Theme.reduceMotion ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                radius: Theme.radiusWindow
                color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, Math.min(1, Theme.panelOpacity + 0.01))
                border.width: 1
                border.color: Theme.line
                clip: true
                focus: win.open
                Keys.onEscapePressed: { if (win.page) win.page = ""; else GlobalState.sidebarOpen = false; }

                // --- página principal ---
                Item {
                    id: main
                    anchors { fill: parent; margins: Theme.s(12) }
                    x: win.page ? -width * 0.3 : 0
                    opacity: win.page ? 0 : 1
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 220 } }

                    Column {
                        id: top
                        width: parent.width
                        spacing: Theme.s(10)

                        // cabecera
                        Item {
                            width: parent.width; height: Theme.s(34)
                            Avatar {
                                id: avatar
                                width: Theme.s(28); height: width
                                anchors.verticalCenter: parent.verticalCenter
                                Rectangle {
                                    anchors.fill: parent; radius: Theme.s(7)
                                    gradient: Gradient { GradientStop { position: 0; color: Qt.lighter(Theme.primaryContainer, 1.3) } GradientStop { position: 1; color: Theme.primaryContainer } }
                                    Label { anchors.centerIn: parent; text: (Quickshell.env("USER") || "?")[0].toUpperCase(); color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold }
                                }
                            }
                            Label { anchors { left: avatar.right; leftMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                                text: Uptime.text; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                            Row {
                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                spacing: Theme.s(2)
                                // Editar los botones rápidos (orden, cuáles, chicos o anchos)
                                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); Icon { text: "edit"; color: Theme.textDim }
                                    onClicked: { GlobalState.sidebarOpen = false; GlobalState.openSettings("quick"); } }
                                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); Icon { text: "restart_alt"; color: Theme.textDim } onClicked: Quickshell.reload(true) }
                                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); Icon { text: "settings"; color: Theme.textDim }
                                    onClicked: { GlobalState.sidebarOpen = false; GlobalState.openSettings(""); } }
                                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); Icon { text: "power_settings_new"; color: Theme.textDim }
                                    onClicked: { GlobalState.sidebarOpen = false; GlobalState.sessionOpen = true; } }
                            }
                        }

                        QuickTiles { width: parent.width; onOpenPage: p => win.page = p }

                        Rectangle {
                            width: parent.width; height: Theme.s(38); radius: Theme.radiusCard; color: Theme.layer2
                            BarButton { id: volIc; x: Theme.s(4); anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
                                Icon { text: Audio.sinkMuted ? "volume_off" : "volume_up"; color: Audio.sinkMuted ? Theme.error : Theme.textDim } onClicked: Audio.toggleMute() }
                            Slider { anchors { left: volIc.right; leftMargin: Theme.s(8); right: volVal.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                                value: Audio.volume; onMoved: v => Audio.setVolume(v) }
                            Label { id: volVal; anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                                text: Math.round(Audio.volume * 100); color: Theme.textDim; width: Theme.s(30); horizontalAlignment: Text.AlignRight }
                        }
                        Rectangle {
                            width: parent.width; height: Theme.s(38); radius: Theme.radiusCard; color: Theme.layer2
                            BarButton { id: micIc; x: Theme.s(4); anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
                                Icon { text: Audio.sourceMuted ? "mic_off" : "mic"; color: Audio.sourceMuted ? Theme.error : Theme.textDim } onClicked: Audio.toggleMicMute() }
                            Slider { anchors { left: micIc.right; leftMargin: Theme.s(8); right: micVal.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                                value: Audio.micVolume; onMoved: v => Audio.setMicVolume(v) }
                            Label { id: micVal; anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                                text: Math.round(Audio.micVolume * 100); color: Theme.textDim; width: Theme.s(30); horizontalAlignment: Text.AlignRight }
                        }

                        MediaCard { width: parent.width }
                    }

                    Item {
                        id: notifCenter
                        anchors { top: top.bottom; topMargin: Theme.s(10); left: parent.left; right: parent.right; bottom: calendar.top; bottomMargin: Theme.s(10) }
                        function resetTabs() { center.resetTabs(); }
                        NotificationCenter { id: center; anchors.fill: parent }
                    }

                    BottomCard { id: calendar; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } }
                }

                // --- páginas de detalle ---
                WifiPage {
                    y: Theme.s(12); width: parent.width - Theme.s(24); height: parent.height - Theme.s(24)
                    x: win.page === "wifi" ? Theme.s(12) : parent.width
                    visible: x < parent.width
                    Behavior on x { Anim { duration: 320 } }
                    onBack: win.page = ""
                }
                BluetoothPage {
                    y: Theme.s(12); width: parent.width - Theme.s(24); height: parent.height - Theme.s(24)
                    x: win.page === "bluetooth" ? Theme.s(12) : parent.width
                    visible: x < parent.width
                    Behavior on x { Anim { duration: 320 } }
                    onBack: win.page = ""
                }
                Repeater {
                    model: ["output", "input"]
                    AudioPage {
                        required property string modelData
                        input: modelData === "input"
                        y: Theme.s(12); width: parent.width - Theme.s(24); height: parent.height - Theme.s(24)
                        x: win.page === modelData ? Theme.s(12) : parent.width
                        visible: x < parent.width
                        Behavior on x { Anim { duration: 320 } }
                        onBack: win.page = ""
                    }
                }
            }
        }
    }
}
