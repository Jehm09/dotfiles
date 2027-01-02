pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Particles
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.common.widgets

// Fireworks over every screen at 00:00 on January 1st (Settings → Calendar). Clicks go through, and nothing is loaded the rest
// of the year. Try it: `ipc call fireworks play`.
Scope {
    id: root
    property bool playing: false
    property int year: 0
    function play() {
        if (playing || Theme.reduceMotion) return;
        const now = new Date();
        year = now.getMonth() === 11 ? now.getFullYear() + 1 : now.getFullYear();
        playing = true;
    }

    SystemClock {
        precision: SystemClock.Minutes
        onDateChanged: if (Config.options.calendar.newYearFireworks && date.getMonth() === 0 && date.getDate() === 1 && date.getHours() === 0 && date.getMinutes() === 0) root.play()
    }
    Timer { running: root.playing; interval: 26000; onTriggered: root.playing = false }
    IpcHandler {
        target: "fireworks"
        function play(): void { root.play(); }
        function stop(): void { root.playing = false; }
    }

    Variants {
        model: root.playing ? Quickshell.screens : []
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:fireworks"
            color: "transparent"
            mask: Region {}

            property bool launching: true
            Timer { running: true; interval: 21000; onTriggered: win.launching = false }      // the last ones fade before closing

            ParticleSystem { id: sky }
            Repeater {
                // Real firework colors, not the theme's: one accent would make them all alike
                model: ["#ffd166", "#ff5d73", "#5cc8ff", "#b58cff", "#7ee787", "#ffffff"]
                ImageParticle {
                    required property string modelData
                    required property int index
                    system: sky
                    groups: ["c" + index]
                    source: "qrc:///particleresources/glowdot.png"
                    color: modelData
                    colorVariation: 0.12
                    alpha: 1
                    entryEffect: ImageParticle.None
                }
            }
            Gravity { system: sky; magnitude: Theme.s(70); angle: 90 }
            Friction { system: sky; factor: 0.9 }

            // Each rocket climbs leaving a trail and bursts where it stops
            Repeater {
                model: 5
                Item {
                    id: rocket
                    required property int index
                    property int tone: 0
                    property real peak: 0
                    function launch() {
                        tone = Math.floor(Math.random() * 6);
                        x = win.width * (0.08 + Math.random() * 0.84);
                        y = win.height;
                        peak = win.height * (0.12 + Math.random() * 0.38);
                        climb.restart();
                    }
                    Timer { running: true; interval: 150 + rocket.index * 420; onTriggered: rocket.launch() }
                    NumberAnimation { id: climb; target: rocket; property: "y"; to: rocket.peak; duration: 950; easing.type: Easing.OutQuad
                        onFinished: { burst.burst(260); again.restart(); } }
                    Timer { id: again; interval: 350 + Math.random() * 1100; onTriggered: if (win.launching) rocket.launch() }
                    Emitter {
                        system: sky; group: "c" + rocket.tone
                        enabled: climb.running
                        width: 2; height: 2
                        emitRate: 90; lifeSpan: 450
                        size: Theme.s(16); endSize: 0
                        velocity: AngleDirection { angle: 90; angleVariation: 20; magnitude: Theme.s(40) }
                    }
                    Emitter {
                        id: burst
                        system: sky; group: "c" + rocket.tone
                        enabled: false
                        width: 2; height: 2
                        lifeSpan: 1700; lifeSpanVariation: 600
                        size: Theme.s(26); sizeVariation: Theme.s(10); endSize: 0
                        maximumEmitted: 900
                        velocity: AngleDirection { angleVariation: 180; magnitude: Theme.s(230); magnitudeVariation: Theme.s(150) }
                    }
                }
            }

            Label {
                id: number
                anchors.centerIn: parent
                text: root.year
                color: "white"
                style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.35)
                font.pixelSize: Theme.s(150); font.weight: Font.Bold
                opacity: 0; scale: 0.8
                SequentialAnimation {
                    running: true
                    PauseAnimation { duration: 1100 }
                    ParallelAnimation {
                        NumberAnimation { target: number; property: "opacity"; to: 1; duration: 700 }
                        Anim { target: number; property: "scale"; to: 1; duration: 900 }
                    }
                    PauseAnimation { duration: 17500 }
                    NumberAnimation { target: number; property: "opacity"; to: 0; duration: 1500 }
                }
            }
        }
    }
}
