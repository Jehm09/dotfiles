import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Column against the screen edge with every control: main buttons, volume and mic, tasks, timer and session.
// What needs room (details, all the buttons) opens as a page in the panel beside it.
Item {
    id: root
    property string page: ""          // the open one: its button stays marked
    signal pageRequested(string page)
    implicitWidth: Theme.s(64)

    component RailButton: BarButton {
        id: button
        property string icon
        property string page: ""
        property bool on: false
        readonly property bool current: page !== "" && root.page === page
        anchors.horizontalCenter: parent?.horizontalCenter
        implicitWidth: Theme.s(44); implicitHeight: Theme.s(36)
        radius: height / 2
        baseColor: current ? Theme.layer4 : "transparent"
        Icon { text: button.icon; size: Theme.s(20); color: button.on ? Theme.primary : button.current ? Theme.textHi : Theme.text }
        onClicked: if (page) root.pageRequested(page)
    }
    component Divider: Rectangle { anchors.horizontalCenter: parent?.horizontalCenter; width: Theme.s(28); height: 1; color: Theme.line }

    // On a short screen the levels shrink first and then the column scrolls
    Flickable {
        id: flick
        anchors { fill: parent; topMargin: Theme.s(12); bottomMargin: session.height + Theme.s(20) }
        contentHeight: controls.height
        interactive: contentHeight > height + 1
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds
        readonly property real levelHeight: Math.max(Theme.s(110), Math.min(Theme.s(190), (height - (controls.height - levels.height) - levels.spacing) / 2))

        Column {
            id: controls
            width: parent.width
            spacing: Theme.s(10)
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.s(6)
                QuickTiles { id: tiles; compact: true; width: Theme.s(44); onOpenPage: p => root.pageRequested(p) }
                RailButton { icon: "apps"; page: "tiles"; tooltip: "All buttons" }
            }
            Divider {}
            Column {
                id: levels
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.s(4)
                LevelSlider {
                    height: flick.levelHeight
                    label: "Volume"
                    icon: Audio.sinkMuted ? "volume_off" : "volume_up"
                    muted: Audio.sinkMuted; value: Audio.volume
                    menuTooltip: "Outputs and apps"
                    onMoved: v => Audio.setVolume(v)
                    onMuteToggled: Audio.toggleMute()
                    onMenuRequested: root.pageRequested("output")
                }
                LevelSlider {
                    height: flick.levelHeight
                    label: "Microphone"
                    icon: Audio.sourceMuted ? "mic_off" : "mic"
                    muted: Audio.sourceMuted; value: Audio.micVolume
                    menuTooltip: "Microphones"
                    onMoved: v => Audio.setMicVolume(v)
                    onMuteToggled: Audio.toggleMicMute()
                    onMenuRequested: root.pageRequested("input")
                }
            }
            Divider {}
            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.s(2)
                RailButton { icon: "task_alt"; page: "tasks"; tooltip: Todo.pending ? `Tasks · ${Todo.pending} pending` : "Tasks"
                    Label { visible: Todo.pending > 0; anchors.verticalCenter: parent.verticalCenter; text: Todo.pending; color: Theme.textDim; font.pixelSize: Theme.s(11) } spacing: Theme.s(2); padding: Theme.s(2) }
                RailButton { icon: "timer"; page: "timer"; on: Timers.pomoRunning || Timers.swRunning
                    tooltip: Timers.pomoRunning ? `Pomodoro · ${Math.ceil(Timers.pomoRemaining / 60)} min left` : Timers.swRunning ? "Stopwatch running" : "Timer" }
            }
        }
    }
    Column {
        id: session
        anchors { bottom: parent.bottom; bottomMargin: Theme.s(12); left: parent.left; right: parent.right }
        spacing: Theme.s(2)
        RailButton { icon: "restart_alt"; tooltip: "Restart the shell"; onClicked: Quickshell.reload(true) }
        RailButton { icon: "settings"; tooltip: "Settings"; onClicked: { GlobalState.sidebarOpen = false; GlobalState.openSettings(""); } }
        RailButton { icon: "lock"; tooltip: "Lock"; onClicked: { GlobalState.sidebarOpen = false; Session.lock(); } }
        RailButton { icon: "power_settings_new"; tooltip: "Power"; onClicked: { GlobalState.sidebarOpen = false; GlobalState.sessionOpen = true; } }
    }
}
