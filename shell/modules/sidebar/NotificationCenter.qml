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
            model: Notifs.list
            boundsBehavior: Flickable.StopAtBounds
            delegate: NotificationItem {
                required property var modelData
                width: list.width
                notification: modelData
                now: root.now
                onDismissed: modelData.dismiss()
            }
            add: Transition { ParallelAnimation { Anim { property: "x"; from: list.width; to: 0; duration: 350 } NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 } } }
            remove: Transition { ParallelAnimation { Anim { property: "x"; to: list.width; duration: 280; easing.bezierCurve: Theme.curveAccel } NumberAnimation { property: "opacity"; to: 0; duration: 250 } } }
            displaced: Transition { Anim { property: "y"; duration: 300 } }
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
                onClicked: Notifs.clearAll()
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
