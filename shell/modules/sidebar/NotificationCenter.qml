import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Bloque central del sidebar: historial de notificaciones o mezclador de volumen por app.
Rectangle {
    id: root
    radius: Theme.radiusCard
    color: Theme.layer2
    border.width: 1
    border.color: Theme.line
    property date now: new Date()
    function resetTabs() { tabs.current = 0; }
    Timer { interval: 30000; running: root.visible; repeat: true; onTriggered: root.now = new Date() }

    Tabs {
        id: tabs
        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: Theme.s(6); rightMargin: Theme.s(6) }
        tabs: [{ icon: "notifications", text: "Notifications", badge: Notifs.count }, { icon: "tune", text: "Volume mixer" }]
    }

    // --- notificaciones ---
    Item {
        anchors { top: tabs.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.s(6) }
        visible: tabs.current === 0

        ListView {
            id: list
            anchors { top: parent.top; left: parent.left; right: parent.right; bottom: footer.top }
            clip: true
            spacing: Theme.s(4)
            // ScriptModel: altas y bajas de a una (con un arreglo la lista se rearma entera y no hay animación)
            model: ScriptModel { values: Notifs.list }
            boundsBehavior: Flickable.StopAtBounds
            // Salida: se desliza a la derecha y se desvanece, después cierra su hueco y recién ahí se descarta
            // (al descartarla la notificación deja de existir: animarla después dejaría la tarjeta vacía)
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                width: list.width
                property real collapse: 1
                height: card.implicitHeight * collapse
                clip: collapse < 1
                property bool leaving: false
                // batch (Clear all): solo sale; el hueco no se cierra para que no suban las de abajo
                property bool batch: false
                function leave(delay, batch) {
                    if (leaving) return;
                    leaving = true;
                    row.batch = batch ?? false;
                    out.delay = delay ?? 0;
                    out.start();
                }
                NotificationItem {
                    id: card
                    width: parent.width
                    notification: row.modelData
                    now: root.now
                    onDismissed: row.leave(0)
                }
                SequentialAnimation {
                    id: out
                    property int delay: 0
                    PauseAnimation { duration: out.delay }
                    ParallelAnimation {
                        Anim { target: card; property: "x"; to: list.width * 0.6; duration: 260; easing.bezierCurve: Theme.curveAccel }
                        NumberAnimation { target: card; property: "opacity"; to: 0; duration: 220 }
                    }
                    Anim { target: row; property: "collapse"; to: row.batch ? 1 : 0; duration: 220 }
                    ScriptAction { script: if (!row.batch) row.modelData?.dismiss() }
                }
            }
            add: Transition { ParallelAnimation { Anim { property: "x"; from: list.width; to: 0; duration: 350 } NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 } } }
            // Si una entrada nueva corta la animación de entrada de otra, la desplazada termina visible y en su lugar
            displaced: Transition { ParallelAnimation { Anim { property: "y"; duration: 300 } Anim { property: "x"; to: 0; duration: 300 } NumberAnimation { property: "opacity"; to: 1; duration: 200 } } }

            // Borrar todas: las visibles salen en cascada sin cerrar su hueco (si no, las de abajo suben y se
            // quedan quietas hasta el final); cuando sale la última se descartan todas juntas
            function clearAll() {
                let delay = 0;
                for (let i = 0; i < count; i++) {
                    const it = itemAtIndex(i);
                    if (it && it.y + it.height > contentY && it.y < contentY + height) { it.leave(delay, true); delay += 45; }
                }
                clearRest.items = [...Notifs.list];
                clearRest.interval = delay + 300;
                clearRest.restart();
            }
            Timer { id: clearRest; property var items: []; onTriggered: { for (const n of items) n?.dismiss(); items = []; } }
        }
        Column {
            anchors.centerIn: list
            visible: Notifs.count === 0
            spacing: Theme.s(6)
            Icon { anchors.horizontalCenter: parent.horizontalCenter; text: "notifications_off"; size: Theme.s(28); color: Theme.outline }
            Label { text: "You're all caught up"; color: Theme.outline }
        }
        Item {
            id: footer
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: Theme.s(34)
            Label { anchors.verticalCenter: parent.verticalCenter; x: Theme.s(6); text: Notifs.count ? `${Notifs.count} notifications` : ""; color: Theme.textDim; font.pixelSize: Theme.s(12) }
            BarButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: Notifs.count > 0
                baseColor: Theme.layer3
                padding: Theme.s(10)
                Icon { text: "clear_all"; size: Theme.s(16) }
                Label { text: "Clear all"; font.pixelSize: Theme.s(12) }
                onClicked: list.clearAll()
            }
        }
    }

    // --- mezclador ---
    ListView {
        id: mixer
        anchors { top: tabs.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.s(10) }
        visible: tabs.current === 1
        clip: true
        spacing: Theme.s(4)
        model: Audio.streams
        delegate: Item {
            required property var modelData
            width: mixer.width
            height: Theme.s(40)
            AppIcon {
                id: ic
                anchors.verticalCenter: parent.verticalCenter
                size: Theme.s(22)
                source: AppIcons.forApp(Audio.streamIcon(modelData))
                fallback: "music_note"
            }
            Label {
                id: nm
                anchors { left: ic.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                width: Theme.s(80)
                text: Audio.streamName(modelData)
            }
            Slider {
                anchors { left: nm.right; leftMargin: Theme.s(8); right: val.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                value: modelData.audio?.volume ?? 0
                onMoved: v => { if (modelData.audio) modelData.audio.volume = v; }
            }
            Label { id: val; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: Theme.s(30); horizontalAlignment: Text.AlignRight; text: Math.round((modelData.audio?.volume ?? 0) * 100); color: Theme.textDim }
        }
        Label { anchors.centerIn: parent; visible: mixer.count === 0; text: "No apps playing audio"; color: Theme.outline }
    }
}
