import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Control center: you and the session, connections beside the music, quick buttons, levels and the
// notifications below. What needs room opens as a page in place of the controls.
Column {
    id: root
    property real progress: 1
    property real maxHeight: Theme.s(1000)
    property var trail: []             // pages open, the last one showing: back returns to the previous one
    readonly property string page: trail[trail.length - 1] ?? ""
    function open(p) { trail = [...trail, p]; }
    function back() { if (!trail.length) return false; trail = trail.slice(0, -1); return true; }
    spacing: Theme.s(10)

    component HeadButton: BarButton {
        property string icon
        property color tint: Theme.text
        implicitWidth: Theme.s(30); implicitHeight: Theme.s(32)
        Icon { text: parent.parent.icon; size: Theme.s(18); color: parent.parent.tint }
    }

    PanelCard {
        z: 3
        width: parent.width; progress: root.progress
        pad: Theme.s(12)
        Item {
            width: parent.width; height: Theme.s(36)
            ProfileRow { anchors.left: parent.left; anchors.right: actions.left; anchors.rightMargin: Theme.s(6) }
            Row {
                id: actions
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                HeadButton { icon: "task_alt"; active: root.page === "tasks"; tooltip: Todo.pending ? `Tasks · ${Todo.pending} pending` : "Tasks"
                    onClicked: active ? root.back() : root.open("tasks") }
                HeadButton { icon: "timer"; active: root.page === "timer"; tint: Timers.pomoRunning || Timers.swRunning ? Theme.primary : Theme.text
                    tooltip: Timers.pomoRunning ? `Pomodoro · ${Math.ceil(Timers.pomoRemaining / 60)} min left` : Timers.swRunning ? "Stopwatch running" : "Timer"
                    onClicked: active ? root.back() : root.open("timer") }
                HeadButton { icon: "restart_alt"; tooltip: "Restart the shell"; onClicked: Quickshell.reload(true) }
                HeadButton { icon: "settings"; tooltip: "Settings"; onClicked: { GlobalState.panel = ""; GlobalState.openSettings(""); } }
                HeadButton { icon: "lock"; tooltip: "Lock"; onClicked: { GlobalState.panel = ""; Session.lock(); } }
                HeadButton { icon: "power_settings_new"; tooltip: "Power"; onClicked: GlobalState.show("session") }
            }
        }
    }

    PanelCard {
        id: pageCard
        visible: root.page !== ""
        width: parent.width; progress: root.progress; resizes: true
        opacity: visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
        PanelPage {
            width: parent.width; name: root.page
            maxHeight: root.maxHeight - pageCard.y - Theme.s(28 + 170)      // room for the notifications
            onBack: root.back()
            onOpenPage: p => root.open(p)
        }
    }

    Item {
        z: 2
        visible: root.page === ""
        width: parent.width; height: links.height
        PanelCard {
            id: links
            width: (parent.width - root.spacing) / 2; progress: root.progress
            pad: Theme.s(12)
            QuickTiles { look: "row"; width: parent.width; onOpenPage: p => root.open(p) }
        }
        PanelCard {
            id: musicCard
            anchors.right: parent.right
            width: links.width; height: links.height; progress: root.progress
            pad: 0
            MiniPlayer { width: musicCard.width; height: musicCard.height; radius: musicCard.radius; active: root.progress > 0; onExpandRequested: root.open("music") }
        }
    }
    PanelCard {
        z: 1
        visible: root.page === ""
        width: parent.width; progress: root.progress
        QuickTiles { look: "circle"; width: parent.width; onOpenPage: p => root.open(p) }
    }
    PanelCard {
        visible: root.page === ""
        width: parent.width; progress: root.progress
        Column {
            width: parent.width
            spacing: Theme.s(10)
            LevelBar {
                width: parent.width
                label: "Volume"
                icon: Audio.sinkMuted ? "volume_off" : "volume_up"
                muted: Audio.sinkMuted; value: Audio.volume
                menuTooltip: "Outputs and apps"
                onMoved: v => Audio.setVolume(v)
                onMuteToggled: Audio.toggleMute()
                onMenuRequested: root.open("output")
            }
            LevelBar {
                width: parent.width
                label: "Microphone"
                icon: Audio.sourceMuted ? "mic_off" : "mic"
                muted: Audio.sourceMuted; value: Audio.micVolume
                menuTooltip: "Microphones"
                onMoved: v => Audio.setMicVolume(v)
                onMuteToggled: Audio.toggleMicMute()
                onMenuRequested: root.open("input")
            }
        }
    }
    // Takes what's left of the screen, and from there it scrolls
    PanelCard {
        id: notifCard
        z: -1
        width: parent.width; progress: root.progress
        NotificationList { width: parent.width; height: Math.min(implicitHeight, Math.max(Theme.s(110), root.maxHeight - notifCard.y - Theme.s(28))) }
    }
}
