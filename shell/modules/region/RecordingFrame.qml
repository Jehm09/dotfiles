pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.services

// Frame around the region being recorded (Super+R), to see what goes into the video.
// Drawn just outside the region (not in the recording) and lets clicks through.
Variants {
    model: Quickshell.screens

    LazyLoader {
        id: loader
        required property ShellScreen modelData
        readonly property var r: Recorder.region
        // Only on the monitors the region touches
        active: Recorder.recording && !!r && r.x < modelData.x + modelData.width && r.x + r.w > modelData.x
            && r.y < modelData.y + modelData.height && r.y + r.h > modelData.y

        PanelWindow {
            id: win
            screen: loader.modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:recordframe"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}

            readonly property real gap: Theme.s(3)        // spacing so the border isn't in the video
            readonly property real line: Theme.s(3)
            // On stop, the region goes null an instant before the window closes: keep the last one
            property var last: loader.r ?? ({ x: 0, y: 0, w: 0, h: 0 })
            readonly property var current: loader.r
            onCurrentChanged: if (current) last = current
            Rectangle {
                x: win.last.x - loader.modelData.x - win.gap - win.line
                y: win.last.y - loader.modelData.y - win.gap - win.line
                width: win.last.w + 2 * (win.gap + win.line)
                height: win.last.h + 2 * (win.gap + win.line)
                color: "transparent"
                radius: Theme.s(6)
                border.width: win.line
                border.color: Theme.error
                // Pulses slowly, like the red dot on the bar
                SequentialAnimation on opacity {
                    running: true; loops: Animation.Infinite
                    NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                }
            }
        }
    }
}
