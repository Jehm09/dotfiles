pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import "transitions.js" as Transitions

/**
 * Transition when colors change (light/dark, theme, wallpaper). switchwall.sh calls `freeze` before
 * touching anything: each screen is covered by a frozen capture of itself, so you don't see the
 * bar, GTK, Qt and kitty change each on its own. When done it calls `reveal` and the
 * capture opens in a circle from the cursor (or fades), showing everything already changed.
 *
 * The animation runs on the render thread (UniformAnimator / OpacityAnimator + shader): the shell
 * is repainting all its colors at that very moment and a main-thread animation
 * stuttered at the start.
 * Style in Settings → Themes → Transition (appearance.themeTransition in the config.json shared with
 * switchwall: circle | center | fade | dissolve | wipe | wave | blur | glitch | none; shaders in
 * transitions.js). When only the wallpaper changes, Background animates it with the same style, without freezing.
 * Ported from end-4's shell.
 */
Scope {
    id: root

    readonly property string style: IiConfig.transition
    readonly property int circleDuration: IiConfig.transitionMs
    readonly property int duration: style === "fade" ? Math.round(circleDuration * 0.6) : circleDuration
    // idle | frozen | revealing
    property string phase: "idle"
    // Circle center in global coordinates (Hyprland's) and the radius covering every screen.
    property real originX: 0
    property real originY: 0
    property real maxRadius: 1

    function freeze() {
        if (root.style === "none" || root.phase !== "idle") return;
        root.phase = "frozen";
        cursorProc.running = true;
        safetyTimer.restart();
    }

    function reveal() {
        if (root.phase !== "frozen") return;
        safetyTimer.stop();
        // A frame or two so GTK and kitty finish repainting underneath.
        settleTimer.restart();
    }

    function computeMaxRadius() {
        let max = 0;
        for (const s of Quickshell.screens) {
            for (const cx of [s.x, s.x + s.width]) {
                for (const cy of [s.y, s.y + s.height]) {
                    max = Math.max(max, Math.hypot(cx - root.originX, cy - root.originY));
                }
            }
        }
        root.maxRadius = Math.max(max, 1);
    }

    Process {
        id: cursorProc
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const pos = JSON.parse(text);
                    root.originX = pos.x;
                    root.originY = pos.y;
                } catch (e) {}
                root.computeMaxRadius();
            }
        }
    }

    Timer {
        id: settleTimer
        interval: 40
        onTriggered: {
            root.phase = "revealing";
            finishTimer.restart();
        }
    }

    // The animations live in each window (render thread); this only closes the windows at the end.
    Timer {
        id: finishTimer
        interval: root.duration + 40
        onTriggered: root.phase = "idle"
    }

    // If switchwall dies without notice, the screen doesn't stay frozen.
    Timer {
        id: safetyTimer
        interval: 12000
        onTriggered: root.reveal()
    }

    Variants {
        model: Quickshell.screens
        delegate: Loader {
            id: screenLoader
            required property var modelData
            active: root.phase !== "idle"

            sourceComponent: PanelWindow {
                id: overlayWindow
                screen: screenLoader.modelData
                color: "transparent"
                WlrLayershell.namespace: "shell:themeTransition"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                exclusionMode: ExclusionMode.Ignore
                anchors {
                    left: true
                    right: true
                    top: true
                    bottom: true
                }
                mask: Region {} // no bloquea clics mientras dura

                ScreencopyView {
                    id: frozenScreen
                    anchors.fill: parent
                    captureSource: screenLoader.modelData
                    live: false
                    visible: false // only the shader's texture
                }

                ShaderEffectSource {
                    id: frozenTexture
                    sourceItem: frozenScreen
                    hideSource: true
                    visible: false
                }

                ShaderEffect {
                    id: revealEffect
                    anchors.fill: parent
                    visible: frozenScreen.hasContent
                    property variant source: frozenTexture
                    // Negative = nothing revealed yet.
                    property real revealRadius: -feather
                    property real feather: 1.5
                    // "center": from the center of each screen; "circle": from the cursor (a single wave for all)
                    property point center: root.style === "center" ? Qt.point(width / 2, height / 2)
                        : Qt.point(root.originX - screenLoader.modelData.x, root.originY - screenLoader.modelData.y)
                    property size resolution: Qt.size(width, height)
                    // Styles with progress 0→1 (dissolve, wipe, wave, blur, glitch)
                    property real progress: 0
                    property real cell: 24
                    readonly property var bounds: Transitions.screensBounds(Quickshell.screens)
                    property size offset: Qt.size(screenLoader.modelData.x - bounds.x, screenLoader.modelData.y - bounds.y)
                    property size extent: Qt.size(bounds.width, bounds.height)
                    fragmentShader: Qt.resolvedUrl(Transitions.shaderFor(root.style))
                }

                UniformAnimator {
                    id: progressAnimator
                    target: revealEffect
                    uniform: "progress"
                    from: 0
                    to: 1
                    duration: root.duration
                    easing.type: Easing.InOutQuad
                }

                UniformAnimator {
                    id: circleAnimator
                    target: revealEffect
                    uniform: "revealRadius"
                    from: -revealEffect.feather
                    to: (root.style === "center" ? Math.hypot(revealEffect.width, revealEffect.height) / 2 : root.maxRadius) + revealEffect.feather
                    duration: root.duration
                    // Starts and ends smooth: with OutCubic almost the whole circle opened in the first
                    // ~100 ms and between similar themes it wasn't noticeable.
                    easing.type: Easing.InOutCubic
                }

                OpacityAnimator {
                    id: fadeAnimator
                    target: revealEffect
                    from: 1
                    to: 0
                    duration: root.duration
                    easing.type: Easing.OutQuad
                }

                Connections {
                    target: root
                    function onPhaseChanged() {
                        if (root.phase !== "revealing") return;
                        if (root.style === "fade") fadeAnimator.start();
                        else if (Transitions.usesRadius(root.style)) circleAnimator.start();
                        else progressAnimator.start();
                    }
                }
            }
        }
    }

    // switchwall.sh signals through here (hyprctl dispatch global, ~3 ms) instead of IPC (~50 ms per call).
    GlobalShortcut {
        name: "themeTransitionFreeze"
        description: "Theme transition: freeze the screen (used by switchwall.sh)"
        onPressed: root.freeze()
    }
    GlobalShortcut {
        name: "themeTransitionReveal"
        description: "Theme transition: reveal the new colors (used by switchwall.sh)"
        onPressed: root.reveal()
    }

    IpcHandler {
        target: "themeTransition"

        function freeze(): void {
            root.freeze();
        }

        function reveal(): void {
            root.reveal();
        }
    }
}
