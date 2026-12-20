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
// Se cierran con la X o arrastrándolas hacia un costado.
// Monitor fijo mientras haya popups: cambiar screen de una ventana viva hace crashear a Quickshell.
Scope {
    FocusedScreen { id: fs; shown: Notifs.popups.length > 0; closeDelay: 800 }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: root
            screen: fs.screen
            // Alto de pantalla fijo: si la ventana se achicara al irse una, Hyprland anima el cambio de tamaño
            // escalando la imagen y las demás "rebotan". La máscara deja los clics solo en las tarjetas
            anchors { top: true; right: true; bottom: true }
            margins {
                top: (GlobalState.barVisible ? Theme.s(Config.options.bar.height) : 0) + Theme.s(8)
                right: Theme.s(8)
            }
            // Más ancha que las tarjetas: al arrastrar una a la izquierda se desvanece en vez de cortarse en el borde
            // de la ventana (la máscara deja los clics solo en las tarjetas)
            implicitWidth: Theme.s(400) * 2
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:notifications"
            color: "transparent"
            // Rectángulo explícito: con `item: column` la máscara no sigue a la columna cuando se corre a la derecha
            Component.onCompleted: GlobalState.grabWindows = [...GlobalState.grabWindows, root]
            Component.onDestruction: GlobalState.grabWindows = [...GlobalState.grabWindows].filter(w => w !== root)
            mask: Region { x: column.x; y: column.y; width: column.width; height: column.height }

            HoverHandler { onHoveredChanged: Notifs.paused = hovered }

            Column {
                id: column
                anchors.right: parent.right
                width: Theme.s(400)

                Repeater {
                    // ScriptModel conserva los popups que ya estaban al llegar uno nuevo (no se recrean ni reanima)
                    model: ScriptModel { values: Notifs.popups }
                    delegate: Item {
                        id: slot
                        required property var modelData
                        property bool shown: false
                        property bool dismissing: false     // cerrada con la X: al terminar de salir se descarta
                        property real collapse: 1           // al salir se cierra el hueco y los de abajo suben
                        property real swipe: 0              // corrimiento al arrastrarla o al salir
                        transform: Translate { x: slot.swipe }
                        readonly property bool leaving: !!modelData && !!Notifs.leaving[modelData.id]
                        width: column.width
                        // El espacio entre popups va dentro de cada uno, así también se cierra animado
                        implicitHeight: (item.implicitHeight + Theme.s(8)) * collapse
                        clip: collapse < 1
                        x: shown || Theme.reduceMotion ? 0 : width + Theme.s(20)
                        opacity: shown ? 1 : 0
                        Component.onCompleted: shown = true
                        Behavior on x { enabled: !slot.leaving; Anim { duration: 380 } }
                        Behavior on opacity { enabled: !slot.leaving; NumberAnimation { duration: 250 } }

                        function leave() { if (!out.running) out.start(); }
                        onLeavingChanged: if (leaving) leave()
                        SequentialAnimation {
                            id: out
                            ParallelAnimation {
                                // Sale hacia el lado al que se arrastró (sola, hacia el borde)
                                NumberAnimation { target: slot; property: "swipe"; to: Theme.reduceMotion ? slot.swipe : (slot.swipe < 0 ? -1 : 1) * (slot.width + Theme.s(20)); duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel }
                                NumberAnimation { target: slot; property: "opacity"; to: 0; duration: 220 }
                            }
                            NumberAnimation { target: slot; property: "collapse"; to: 0; duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
                            ScriptAction {
                                script: {
                                    const n = slot.modelData, dismiss = slot.dismissing;
                                    Notifs.dropPopup(n);
                                    if (dismiss) n?.dismiss();
                                }
                            }
                        }

                        // Arrastrarla un tercio de su ancho (o soltarla rápido) la cierra; si no, vuelve a su lugar
                        DragHandler {
                            target: null
                            yAxis.enabled: false
                            enabled: !out.running
                            onTranslationChanged: if (active) slot.swipe = translation.x
                            onActiveChanged: {
                                if (active) { back.stop(); return; }
                                if (Math.abs(slot.swipe) > slot.width / 3 || Math.abs(centroid.velocity.x) > Theme.s(900)) { slot.dismissing = true; slot.leave(); }
                                else back.start();
                            }
                        }
                        NumberAnimation { id: back; target: slot; property: "swipe"; to: 0; duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }

                        NotificationItem {
                            id: item
                            // Se desvanece y se achica mientras se arrastra: a media tarjeta ya casi no se ve
                            readonly property real away: Math.min(1, Math.abs(slot.swipe) / (slot.width * 0.55))
                            opacity: 1 - away
                            scale: 1 - away * 0.06
                            width: parent.width
                            popup: true
                            notification: slot.modelData
                            onDismissed: { slot.dismissing = true; slot.leave(); }
                        }
                    }
                }
            }
        }
    }
}
