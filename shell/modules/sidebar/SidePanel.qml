pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.media

// Content beside the rail: you, the month and what comes next (or a detail page in their place), music and notifications.
Item {
    id: root
    property string page: ""          // "" | wifi | bluetooth | output | input | tiles | tasks | timer
    property bool active: true
    property real maxHeight: Theme.s(1000)
    signal pageRequested(string page)      // "" = back
    readonly property bool resizing: zoneAnim.running     // the panel follows it as is: animating its height too would lag behind
    readonly property bool roomy: maxHeight > Theme.s(840)
    // The list takes what's left, and from there it scrolls
    implicitHeight: Math.min(maxHeight, top.height + notifications.anchors.topMargin + Math.max(Theme.s(110), notifications.implicitHeight))

    Column {
        id: top
        width: parent.width
        spacing: Theme.s(14)
        ProfileRow { width: parent.width; height: implicitHeight }
        Rectangle { width: parent.width; height: 1; color: Theme.line }
        Item {
            id: zone
            width: parent.width
            height: root.page ? Math.max(home.height, Theme.s(420)) : home.height
            Behavior on height { enabled: root.active && !Theme.reduceMotion; Anim { id: zoneAnim; duration: Theme.ms(300) } }
            clip: true
            Column {
                id: home
                width: parent.width
                spacing: Theme.s(14)
                x: root.page ? -width * 0.3 : 0
                opacity: root.page ? 0 : 1
                visible: opacity > 0
                Behavior on x { enabled: !Theme.reduceMotion; Anim { duration: Theme.ms(320) } }
                Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
                DayMonth { width: parent.width; height: implicitHeight }
                Rectangle { visible: root.roomy; width: parent.width; height: 1; color: Theme.line }
                ComingUp { visible: root.roomy; width: parent.width; limit: 3 }
            }
            Loader {
                id: pageLoader
                property string page: ""       // keeps the last one while it slides out
                Connections { target: root; function onPageChanged() { if (root.page) pageLoader.page = root.page; } }
                width: parent.width; height: parent.height
                x: root.page ? 0 : width + Theme.s(8)
                visible: x < width
                Behavior on x { enabled: !Theme.reduceMotion; Anim { duration: Theme.ms(320) } }
                sourceComponent: ({ wifi: wifiPage, bluetooth: bluetoothPage, output: outputPage, input: inputPage, tiles: tilesPage, tasks: tasksPage, timer: timerPage })[page] ?? null
            }
        }
        Rectangle { visible: player.visible; width: parent.width; height: 1; color: Theme.line }
        // Style in Settings → Interface → Music player
        PlayerCard {
            id: player
            visible: !!Media.player
            width: parent.width
            framed: false; pad: style === "ambient" ? Theme.s(12) : 0
            style: Config.options.media.sidebarStyle
            active: visible && root.active
        }
        Rectangle { width: parent.width; height: 1; color: Theme.line }
    }
    NotificationList {
        id: notifications
        anchors { top: top.bottom; topMargin: Theme.s(10); left: parent.left; right: parent.right; bottom: parent.bottom }
    }

    function back() { pageRequested(""); }
    Component { id: wifiPage; WifiPage { onBack: root.back() } }
    Component { id: bluetoothPage; BluetoothPage { onBack: root.back() } }
    Component { id: outputPage; AudioPage { mixer: true; onBack: root.back() } }
    Component { id: inputPage; AudioPage { input: true; onBack: root.back() } }
    Component { id: tasksPage; DetailPage { title: "Tasks"; showSwitch: false; onBack: root.back(); TodoList { anchors.fill: parent } } }
    Component { id: timerPage; DetailPage { title: "Timer"; showSwitch: false; onBack: root.back(); TimerPanel { width: parent.width; height: Math.min(parent.height, Theme.s(280)) } } }
    Component {
        id: tilesPage
        DetailPage {
            title: "All buttons"; showSwitch: false; settingsPage: "quick"
            onBack: root.back()
            Flickable {
                anchors.fill: parent
                contentHeight: allTiles.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                QuickTiles { id: allTiles; width: parent.width; onOpenPage: p => root.pageRequested(p) }
            }
        }
    }
}
