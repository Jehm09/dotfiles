pragma ComponentBehavior: Bound
import QtQuick
import Qt.labs.qmlmodels
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.services

// Overlay de widgets (Super+G), como el de end-4: arriba una barra para abrir widgets y los widgets
// sueltos encima de todo. Esc o un clic en el fondo lo cierran; los widgets fijados quedan a la vista
// en ese monitor. Una ventana por monitor, creada solo mientras hace falta (nunca cambia de `screen`).
Scope {
    id: root

    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property bool here: OverlayState.screenName === modelData.name
            readonly property bool wanted: here && (OverlayState.open || OverlayState.hasPinned)
            // Sigue un momento tras cerrar, para el fundido de salida
            property bool alive: false
            onWantedChanged: if (wanted) { linger.stop(); alive = true; } else linger.restart()
            Timer { id: linger; interval: 250; onTriggered: perScreen.alive = perScreen.wanted }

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
                    WlrLayershell.keyboardFocus: OverlayState.open && perScreen.here ? WlrKeyboardFocus.Exclusive
                        : OverlayState.clickable.length > 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

                    // Abierto: toda la pantalla. Cerrado: solo los widgets fijados que reciben clics
                    Component { id: regionC; Region {} }
                    mask: Region {
                        item: OverlayState.open ? content : null
                        regions: OverlayState.clickable.map(i => regionC.createObject(win, { item: i }))
                    }

                    HyprlandFocusGrab {
                        id: grab
                        windows: [win]
                        onCleared: if (!active) OverlayState.open = false
                    }
                    Timer { id: grabLater; interval: 150; onTriggered: grab.active = OverlayState.open }
                    Connections { target: OverlayState; function onOpenChanged() { grab.active = false; grabLater.restart(); } }
                    Component.onCompleted: grabLater.restart()

                    Item {
                        id: content
                        anchors.fill: parent
                        focus: true
                        Keys.onEscapePressed: OverlayState.open = false

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(0, 0, 0, 0.45)
                            opacity: OverlayState.open && Config.options.overlay.darken ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                        MouseArea { anchors.fill: parent; enabled: OverlayState.open; onClicked: OverlayState.open = false }

                        Item {
                            id: canvas
                            anchors.fill: parent
                            // Entrada: se acerca un poco al crearse la ventana
                            scale: Config.options.overlay.zoomIn && !Theme.reduceMotion ? 1.05 : 1
                            Component.onCompleted: scale = 1
                            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

                            OverlayTaskbar {
                                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.s(48) }
                            }

                            Repeater {
                                model: ScriptModel {
                                    values: OverlayState.opened.map(id => ({ widget: id }))
                                    objectProp: "widget"
                                }
                                delegate: DelegateChooser {
                                    role: "widget"
                                    DelegateChoice { roleValue: "crosshair"; Crosshair {} }
                                    DelegateChoice { roleValue: "fpsLimiter"; FpsLimiter {} }
                                    DelegateChoice { roleValue: "floatingImage"; FloatingImage {} }
                                    DelegateChoice { roleValue: "recorder"; RecorderWidget {} }
                                    DelegateChoice { roleValue: "resources"; ResourcesWidget {} }
                                    DelegateChoice { roleValue: "notes"; Notes {} }
                                    DelegateChoice { roleValue: "volumeMixer"; VolumeMixer {} }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "overlay"
        function toggle(): void { OverlayState.toggle(); }
        function close(): void { OverlayState.open = false; }
    }
    GlobalShortcut { name: "overlayToggle"; description: "Toggle the widget overlay"; onPressed: OverlayState.toggle() }
}
