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
// Se cierran con la X, arrastrándolas hacia un costado o todas con "Clear all" (con 2 o más, debajo de la pila).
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

            // Clear all: salen en cascada sin cerrar su hueco (si no, las de abajo suben mientras salen) y al terminar
            // se descartan todas juntas, igual que con la X de cada una
            property bool clearing: false
            readonly property int showing: Notifs.popups.filter(p => p && !Notifs.leaving[p.id]).length
            function clearAll() {
                const slots = [];
                for (let i = 0; i < popupRep.count; i++) { const s = popupRep.itemAt(i); if (s && !s.isLeaving) slots.push(s); }
                slots.forEach((s, i) => s.leaveInBatch(i * 45));
                clearing = true;
                clearRest.notifs = slots.map(s => s.modelData);
                clearRest.interval = slots.length * 45 + 300;
                clearRest.restart();
            }
            Timer {
                id: clearRest
                property var notifs: []
                onTriggered: { for (const n of notifs) { Notifs.dropPopup(n); n?.dismiss(); } notifs = []; root.clearing = false; }
            }

            Column {
                id: column
                anchors.right: parent.right
                width: Theme.s(400)

                Repeater {
                    id: popupRep
                    // ScriptModel conserva los popups que ya estaban al llegar uno nuevo (no se recrean ni reanima)
                    model: ScriptModel { values: Notifs.popups }
                    delegate: Item {
                        id: slot
                        required property var modelData
                        property bool shown: false
                        property bool dismissing: false     // cerrada con la X: al terminar de salir se descarta
                        // Alto relativo: al entrar se abre (las de abajo bajan suaves) y al salir se cierra (suben)
                        property real collapse: Theme.reduceMotion ? 1 : 0
                        property real drop: 0               // al salir empujada por una nueva: cae por abajo
                        property real swipe: 0              // corrimiento al arrastrarla o al salir
                        transform: Translate { x: slot.swipe; y: slot.drop }
                        readonly property bool leaving: !!modelData && !!Notifs.leaving[modelData.id]
                        width: column.width
                        // El espacio entre popups va dentro de cada uno, así también se cierra animado
                        implicitHeight: (item.implicitHeight + Theme.s(8)) * collapse
                        clip: collapse < 1
                        x: shown || Theme.reduceMotion ? 0 : width + Theme.s(20)
                        opacity: shown ? 1 : 0
                        Component.onCompleted: { shown = true; if (collapse < 1) grow.start(); }
                        NumberAnimation { id: grow; target: slot; property: "collapse"; to: 1; duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
                        Behavior on x { enabled: !slot.leaving; Anim { duration: 380 } }
                        Behavior on opacity { enabled: !slot.leaving; NumberAnimation { duration: 250 } }

                        property bool batch: false          // Clear all: sale sin cerrar su hueco
                        property int delay: 0
                        readonly property bool isLeaving: out.running || overflowOut.running || batch
                        function leave() { if (!out.running) out.start(); }
                        function leaveInBatch(d) { batch = true; delay = d; dismissing = true; leave(); }
                        // Empujada por una nueva (máximo de popups): cae, se achica y se desvanece mientras la nueva
                        // abre su lugar arriba; se lee como una fila que avanza. Sigue en la lista del sidebar
                        // (se lee de Notifs.leaving en el momento: una propiedad aparte podría no estar al día todavía)
                        onLeavingChanged: {
                            if (!leaving) return;
                            if (Notifs.leaving[modelData.id] === "overflow" && !Theme.reduceMotion && !out.running) { grow.stop(); overflowOut.start(); }
                            else leave();
                        }
                        SequentialAnimation {
                            id: overflowOut
                            ParallelAnimation {
                                NumberAnimation { target: slot; property: "drop"; to: Theme.s(28); duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel }
                                NumberAnimation { target: item; property: "scale"; to: 0.94; duration: 320 }
                                NumberAnimation { target: slot; property: "opacity"; to: 0; duration: 280 }
                                NumberAnimation { target: slot; property: "collapse"; to: 0; duration: 320; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
                            }
                            ScriptAction { script: Notifs.dropPopup(slot.modelData) }
                        }
                        SequentialAnimation {
                            id: out
                            PauseAnimation { duration: slot.delay }
                            ParallelAnimation {
                                // Sale hacia el lado al que se arrastró (sola, hacia el borde)
                                NumberAnimation { target: slot; property: "swipe"; to: Theme.reduceMotion ? slot.swipe : (slot.swipe < 0 ? -1 : 1) * (slot.width + Theme.s(20)); duration: 260; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel }
                                NumberAnimation { target: slot; property: "opacity"; to: 0; duration: 220 }
                            }
                            NumberAnimation { target: slot; property: "collapse"; to: slot.batch ? 1 : 0; duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
                            ScriptAction {
                                script: {
                                    if (slot.batch) return;     // las descarta clearAll al terminar la cascada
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
                            enabled: !out.running && !overflowOut.running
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

                // Debajo de la pila, a la derecha: aparece con 2 o más y se va con la cascada
                Item {
                    readonly property bool shown: root.showing >= 2 && !root.clearing
                    width: column.width
                    height: shown ? clearBtn.height + Theme.s(8) : 0
                    opacity: shown ? 1 : 0
                    Behavior on height { Anim { duration: 250 } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    BarButton {
                        id: clearBtn
                        anchors.right: parent.right
                        implicitHeight: Theme.s(30); padding: Theme.s(12)
                        radius: height / 2
                        baseColor: Theme.layer2
                        enabled: parent.shown
                        onClicked: root.clearAll()
                        Icon { text: "clear_all"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "Clear all"; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
        }
    }
}
