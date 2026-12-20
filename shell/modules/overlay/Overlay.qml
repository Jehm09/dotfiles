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
// en su monitor. Una ventana por monitor, creada solo mientras hace falta (nunca cambia de `screen`):
// `editing` en el monitor donde se abrió; en los demás, solo sus fijados.
Scope {
    id: root

    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property ShellScreen modelData
            readonly property bool editing: OverlayState.open && OverlayState.screenName === modelData.name
            readonly property var pinnedHere: OverlayState.pinnedOn(modelData.name)
            readonly property bool wanted: editing || pinnedHere.length > 0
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
                    readonly property bool editing: perScreen.editing
                    // Widgets fijados de esta ventana que reciben clics (la lista es de todos los monitores)
                    readonly property var clickableHere: OverlayState.clickable.filter(i => {
                        for (let p = i; p; p = p.parent) if (p === content) return true;
                        return false;
                    })
                    WlrLayershell.keyboardFocus: editing ? WlrKeyboardFocus.Exclusive
                        : clickableHere.length > 0 ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

                    // Abierto: toda la pantalla. Cerrado: solo los widgets fijados que reciben clics
                    Component { id: regionC; Region {} }
                    mask: Region {
                        item: win.editing ? content : null
                        regions: win.clickableHere.map(i => regionC.createObject(win, { item: i }))
                    }

                    HyprlandFocusGrab {
                        id: grab
                        windows: [win]
                        onCleared: if (!active) OverlayState.open = false
                    }
                    Timer { id: grabLater; interval: 150; onTriggered: grab.active = win.editing }
                    onEditingChanged: { grab.active = false; grabLater.restart(); }
                    Component.onCompleted: grabLater.restart()

                    Item {
                        id: content
                        anchors.fill: parent
                        focus: true
                        Keys.onEscapePressed: OverlayState.open = false

                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(0, 0, 0, 0.45)
                            opacity: win.editing && Config.options.overlay.darken ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                        }
                        MouseArea { anchors.fill: parent; enabled: win.editing; onClicked: OverlayState.open = false }

                        Item {
                            id: canvas
                            anchors.fill: parent
                            // Lo leen OverlayWidget y OverlayTaskbar (son hijos directos)
                            readonly property bool editing: win.editing
                            // Entrada: se acerca un poco al crearse la ventana
                            scale: Config.options.overlay.zoomIn && !Theme.reduceMotion ? 1.05 : 1
                            Component.onCompleted: scale = 1
                            Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

                            OverlayTaskbar {
                                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.s(48) }
                            }

                            Repeater {
                                model: ScriptModel {
                                    values: (win.editing ? OverlayState.opened : perScreen.pinnedHere).map(id => ({ widget: id }))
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
