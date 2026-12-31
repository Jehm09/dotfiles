pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Floating volume / mic / brightness indicator. Shows only when something changes (not at startup).
Singleton {
    id: root
    property bool visible: false
    property string kind: "volume"     // volume | mic | brightness
    property real value: 0
    property bool muted: false
    property bool ready: false

    function show(k, v, m) {
        // The panels with levels already show it
        if (!ready || ["controls", "output", "input"].includes(GlobalState.panel)) return;
        kind = k; value = v; muted = m ?? false;
        visible = true;
        hide.restart();
    }
    Timer { id: hide; interval: Config.options.osd.timeout; onTriggered: root.visible = false }
    Timer { running: true; interval: 1500; onTriggered: root.ready = true }

    Connections {
        target: Audio
        function onVolumeChanged() { root.show("volume", Audio.volume, Audio.sinkMuted); }
        function onSinkMutedChanged() { root.show("volume", Audio.volume, Audio.sinkMuted); }
        function onMicVolumeChanged() { root.show("mic", Audio.micVolume, Audio.sourceMuted); }
        function onSourceMutedChanged() { root.show("mic", Audio.micVolume, Audio.sourceMuted); }
    }

    // Brightness: brightnessctl (laptops). Does nothing on desktop monitors without a backlight.
    Process {
        id: bright
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /(\d+)%/.exec(text);
                if (m) root.show("brightness", Number(m[1]) / 100);
            }
        }
    }
    function brightness(delta) {
        bright.command = ["bash", "-c", `brightnessctl -m s ${delta} | cut -d, -f4`];
        bright.running = true;
    }
    IpcHandler {
        target: "brightness"
        function increment(): void { root.brightness("5%+"); }
        function decrement(): void { root.brightness("5%-"); }
    }
}
