import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import qs.common
import qs.common.widgets
import qs.services

// Notification popups top right under the bar, on the focused monitor. They slide in from the edge,
// leave by themselves (Settings → Interface; critical ones stay) and pause with the mouse over them.
// Closed with the X, by dragging them sideways, or all with "Clear all" (with 2 or more, below the stack).
// Fixed monitor while there are popups: changing a live window's screen crashes Quickshell.
Scope {
    FocusedScreen { id: fs; shown: Notifs.popups.length > 0; closeDelay: 800 * Math.max(1, Theme.motion) }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: root
            screen: fs.screen
            // Fixed screen height: if the window shrank when one leaves, Hyprland animates the resize by
            // scaling the image and the others "bounce". The mask leaves clicks only on the cards
            anchors { top: true; right: true; bottom: true }
            margins {
                top: (GlobalState.barVisible ? Theme.s(Config.options.bar.height) + (Config.options.bar.style === "floating" ? Theme.s(6) : 0) : 0) + Theme.s(10)
                right: 0      // up to the edge: they come in from outside the screen
            }
            // Wider than the cards: dragging one left fades it out instead of cutting it at the window
            // edge (the mask leaves clicks only on the cards)
            implicitWidth: Theme.s(850)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:notifications"
            color: "transparent"
            // Explicit rectangle: with `item: column` the mask doesn't follow the column when it shifts right
            Component.onCompleted: GlobalState.grabWindows = [...GlobalState.grabWindows, root]
            Component.onDestruction: GlobalState.grabWindows = [...GlobalState.grabWindows].filter(w => w !== root)
            mask: Region { x: column.x; y: column.y; width: column.width; height: column.height }

            FirstFrame { id: firstFrame }
            HoverHandler { onHoveredChanged: Notifs.paused = hovered }
            // The controls list them already
            Connections {
                target: GlobalState
                function onPanelChanged() { if (GlobalState.panel === "controls") for (const n of [...Notifs.popups]) Notifs.hidePopup(n); }
            }

            // Clear all: they leave in cascade without closing their gap (otherwise the ones below rise while leaving) and
            // when done they're all dismissed together, same as with each one's X
            property bool clearing: false
            readonly property int showing: Notifs.popups.filter(p => p && !Notifs.leaving[p.id]).length
            function clearAll() {
                const slots = [];
                for (let i = 0; i < popupRep.count; i++) { const s = popupRep.itemAt(i); if (s && !s.isLeaving) slots.push(s); }
                slots.forEach((s, i) => s.leaveInBatch(i * 45));
                clearing = true;
                clearRest.notifs = slots.map(s => s.modelData);
                clearRest.interval = slots.length * 45 + Theme.ms(260) + 40;
                clearRest.restart();
            }
            Timer {
                id: clearRest
                property var notifs: []
                onTriggered: { for (const n of notifs) { Notifs.dropPopup(n); n?.dismiss(); } notifs = []; root.clearing = false; }
            }

            Column {
                id: column
                // A panel at the right edge takes their place: they move beside it
                readonly property bool beside: !["", "calendar", "weather", "controls"].includes(GlobalState.panel)
                anchors { right: parent.right; rightMargin: Theme.s(beside ? 420 : 10) }
                Behavior on anchors.rightMargin { enabled: !Theme.reduceMotion; Anim { duration: Theme.durNormal } }
                width: Theme.s(400)

                Repeater {
                    id: popupRep
                    // ScriptModel keeps existing popups when a new one arrives (not recreated or re-animated)
                    model: ScriptModel { values: Notifs.popups }
                    delegate: Item {
                        id: slot
                        required property var modelData
                        property bool created: false
                        readonly property bool shown: created && firstFrame.done
                        property bool dismissing: false     // closed with the X: dismissed once it finishes leaving
                        // Relative height: on enter it opens (the ones below slide down) and on exit it closes (they rise)
                        property real collapse: Theme.reduceMotion ? 1 : 0
                        property real drop: 0               // when pushed out by a new one: falls off the bottom
                        property real swipe: 0              // offset while dragging or leaving
                        transform: Translate { x: slot.swipe; y: slot.drop }
                        readonly property bool leaving: !!modelData && !!Notifs.leaving[modelData.id]
                        width: column.width
                        // The space between popups lives inside each one, so it also closes animated
                        implicitHeight: (item.implicitHeight + Theme.s(8)) * collapse
                        clip: collapse < 1
                        x: shown || Theme.reduceMotion ? 0 : width + Theme.s(30)
                        opacity: shown || !Theme.reduceMotion ? 1 : 0
                        Component.onCompleted: created = true
                        onShownChanged: if (shown && collapse < 1) grow.start()
                        NumberAnimation { id: grow; target: slot; property: "collapse"; to: 1; duration: Theme.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
                        Behavior on x { enabled: !slot.leaving; NumberAnimation { duration: Theme.ms(280); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard } }
                        Behavior on opacity { enabled: !slot.leaving; NumberAnimation { duration: Theme.ms(250) } }

                        property bool batch: false          // Clear all: leaves without closing its gap
                        property int delay: 0
                        readonly property bool isLeaving: out.running || overflowOut.running || batch
                        function leave() { if (!out.running) out.start(); }
                        function leaveInBatch(d) { batch = true; delay = d; dismissing = true; leave(); }
                        // Pushed out by a new one (popup max): falls, shrinks and fades while the new one
                        // opens its spot on top; it reads as a row moving forward. It stays in the list
                        // (read from Notifs.leaving at that moment: a separate property might not be up to date yet)
                        onLeavingChanged: {
                            if (!leaving) return;
                            if (Notifs.leaving[modelData.id] === "overflow" && !Theme.reduceMotion && !out.running) { grow.stop(); overflowOut.start(); }
                            else leave();
                        }
                        SequentialAnimation {
                            id: overflowOut
                            ParallelAnimation {
                                NumberAnimation { target: slot; property: "drop"; to: Theme.s(28); duration: Theme.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel }
                                NumberAnimation { target: item; property: "scale"; to: 0.94; duration: Theme.ms(240) }
                                NumberAnimation { target: slot; property: "opacity"; to: 0; duration: Theme.ms(280) }
                                NumberAnimation { target: slot; property: "collapse"; to: 0; duration: Theme.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
                            }
                            ScriptAction { script: Notifs.dropPopup(slot.modelData) }
                        }
                        SequentialAnimation {
                            id: out
                            PauseAnimation { duration: slot.delay }
                            ParallelAnimation {
                                // Leaves toward the side it was dragged to (alone, toward the edge)
                                NumberAnimation { target: slot; property: "swipe"; to: Theme.reduceMotion ? slot.swipe : (slot.swipe < 0 ? -1 : 1) * (slot.width + Theme.s(30)); duration: Theme.ms(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveAccel }
                                NumberAnimation { target: slot; property: "opacity"; to: 0; duration: Theme.ms(220) }
                            }
                            NumberAnimation { target: slot; property: "collapse"; to: slot.batch ? 1 : 0; duration: Theme.ms(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }
                            ScriptAction {
                                script: {
                                    if (slot.batch) return;     // clearAll dismisses them when the cascade ends
                                    const n = slot.modelData, dismiss = slot.dismissing;
                                    Notifs.dropPopup(n);
                                    if (dismiss) n?.dismiss();
                                }
                            }
                        }

                        // Dragging it a third of its width (or releasing fast) closes it; otherwise it goes back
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
                        NumberAnimation { id: back; target: slot; property: "swipe"; to: 0; duration: Theme.ms(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveDecel }

                        NotificationItem {
                            id: item
                            // Fades and shrinks while dragged: at half a card it's almost gone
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

                // Below the stack, on the right: shows with 2 or more and leaves with the cascade
                Item {
                    readonly property bool shown: root.showing >= 2 && !root.clearing
                    width: column.width
                    height: shown ? clearBtn.height + Theme.s(8) : 0
                    opacity: shown ? 1 : 0
                    Behavior on height { Anim { duration: Theme.ms(250) } }
                    Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
                    BarButton {
                        id: clearBtn
                        anchors.right: parent.right
                        implicitHeight: Theme.s(30); padding: Theme.s(12)
                        radius: height / 2
                        baseColor: Theme.bg
                        border.width: 1; border.color: Theme.line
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
