pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.modules.media

// One of the detail pages by name, as tall as its content: on its own from a bar icon, or inside the controls with a back button.
Loader {
    id: root
    property string name
    property bool direct: false
    property real maxHeight: Theme.s(560)
    signal back()
    signal openPage(string page)
    height: Math.min(item?.implicitHeight ?? 0, maxHeight, Theme.s(560))
    sourceComponent: ({ wifi: wifi, bluetooth: bluetooth, output: output, input: input, tiles: tiles, tasks: tasks, timer: timer, music: music })[name] ?? null

    Component { id: wifi; WifiPage { showBack: !root.direct; onBack: root.back() } }
    Component { id: bluetooth; BluetoothPage { showBack: !root.direct; onBack: root.back() } }
    Component { id: output; AudioPage { mixer: true; showBack: !root.direct; onBack: root.back() } }
    Component { id: input; AudioPage { input: true; showBack: !root.direct; onBack: root.back() } }
    Component { id: tasks; DetailPage { title: "Tasks"; showSwitch: false; bodyHeight: Theme.s(280); onBack: root.back(); TodoList { anchors.fill: parent } } }
    Component { id: timer; DetailPage { title: "Timer"; showSwitch: false; bodyHeight: Theme.s(280); onBack: root.back(); TimerPanel { anchors.fill: parent } } }
    Component {
        id: music
        DetailPage {
            title: "Music"; showSwitch: false; showBack: !root.direct; settingsPage: "interface"
            bodyHeight: player.implicitHeight
            onBack: root.back()
            // Style in Settings → Interface → Music player
            PlayerCard { id: player; width: parent.width; framed: false; full: true; pad: style === "ambient" ? Theme.s(12) : 0; style: Config.options.media.sidebarStyle }
        }
    }
    Component {
        id: tiles
        DetailPage {
            title: "All buttons"; showSwitch: false; settingsPage: "quick"
            bodyHeight: allTiles.implicitHeight
            onBack: root.back()
            Flickable {
                anchors.fill: parent
                contentHeight: allTiles.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                QuickTiles { id: allTiles; width: parent.width; onOpenPage: p => root.openPage(p) }
            }
        }
    }
}
