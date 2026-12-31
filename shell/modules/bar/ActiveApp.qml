import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets

// Active app name and its window title.
Item {
    id: root
    property var screen
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property var win: Hyprland.activeToplevel
    // Only if the active window is on this monitor's visible workspace
    readonly property bool hasWindow: !!win && win.workspace?.id === monitor?.activeWorkspace?.id
    readonly property string appId: hasWindow ? AppIcons.appIdOf(win) : ""
    readonly property string appName: hasWindow ? (AppIcons.nameFor(appId) || title) : "Desktop"
    readonly property string title: hasWindow ? (win.title ?? "") : ""

    implicitWidth: Math.min(Theme.s(420), content.implicitWidth + Theme.s(20))
    implicitHeight: Theme.s(28)
    clip: true

    Row {
        id: content
        x: Theme.s(10)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.s(8)
        Label { text: root.appName; color: root.hasWindow ? Theme.textHi : Theme.textDim; font.weight: root.hasWindow ? Font.Medium : Font.Normal }
        Label { text: root.title; color: Theme.textDim; width: Math.min(implicitWidth, Theme.s(300)); visible: Config.options.bar.appName !== "class" && text !== "" && text !== root.appName }
    }

    // On app change the text moves up with a short fade
    onAppNameChanged: swap.restart()
    ParallelAnimation {
        id: swap
        NumberAnimation { target: content; property: "opacity"; from: 0; to: 1; duration: Theme.ms(220) }
        Anim { target: content; property: "anchors.verticalCenterOffset"; from: 4; to: 0; duration: Theme.ms(280) }
    }
}
