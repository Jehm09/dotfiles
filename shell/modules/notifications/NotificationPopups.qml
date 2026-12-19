import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import qs.common
import qs.common.widgets
import qs.services

// Popups de notificación arriba a la derecha bajo la barra, en el monitor enfocado. Entran deslizándose
// desde el borde, se van solos (Settings → Interface; las críticas se quedan) y se pausan con el mouse encima.
// Monitor fijo mientras haya popups: cambiar screen de una ventana viva hace crashear a Quickshell.
Scope {
    FocusedScreen { id: fs; shown: Notifs.popups.length > 0; closeDelay: 800 }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: root
            screen: fs.screen
            anchors { top: true; right: true }
            margins {
                top: (GlobalState.barVisible ? Theme.s(Config.options.bar.height) : 0) + Theme.s(8)
                right: Theme.s(8)
            }
            implicitWidth: Theme.s(400)
            implicitHeight: Math.max(1, column.implicitHeight)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:notifications"
            color: "transparent"
            mask: Region { item: column }

            HoverHandler { onHoveredChanged: Notifs.paused = hovered }

            Column {
                id: column
                width: parent.width
                spacing: Theme.s(8)

                Repeater {
                    // ScriptModel conserva los popups que ya estaban al llegar uno nuevo (no se recrean ni reanima)
                    model: ScriptModel { values: Notifs.popups }
                    delegate: Item {
                        id: slot
                        required property var modelData
                        width: column.width
                        implicitHeight: item.implicitHeight
                        x: shown || Theme.reduceMotion ? 0 : width + Theme.s(20)
                        opacity: shown ? 1 : 0
                        property bool shown: false
                        Component.onCompleted: shown = true
                        Behavior on x { Anim { duration: 380 } }
                        Behavior on opacity { NumberAnimation { duration: 250 } }

                        NotificationItem {
                            id: item
                            width: parent.width
                            popup: true
                            notification: slot.modelData
                            onDismissed: slot.modelData.dismiss()
                        }
                    }
                }
            }
        }
    }
}
