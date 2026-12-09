pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "transitions.js" as Transitions

/**
 * Transición al cambiar colores (claro/oscuro, tema, fondo). switchwall.sh llama a `freeze` antes
 * de tocar nada: cada pantalla queda tapada por una captura congelada de sí misma, así no se ve a
 * la barra, GTK, Qt y kitty cambiar cada uno por su cuenta. Al terminar llama a `reveal` y la
 * captura se abre en un círculo desde el cursor (o se funde), mostrando todo ya cambiado.
 *
 * La animación corre en el hilo de render (UniformAnimator / OpacityAnimator + shader): el shell
 * está repintando todos sus colores justo en ese momento y una animación del hilo principal se
 * trababa al arrancar.
 * Estilo en Settings → Themes (appearance.themeTransition: circle | center | fade | dissolve | wipe | wave | blur |
 * glitch | none; los shaders están en transitions.js). Cuando cambia solo el
 * fondo (los colores no salen de él) el mismo estilo lo anima Background, sin congelar la pantalla.
 */
Scope {
    id: root

    readonly property string style: Config.options.appearance.themeTransition ?? "circle"
    readonly property int circleDuration: Config.options.appearance.themeTransitionDuration ?? 650
    readonly property int duration: style === "fade" ? Math.round(circleDuration * 0.6) : circleDuration
    // idle | frozen | revealing
    property string phase: "idle"
    // Centro del círculo en coordenadas globales (las de Hyprland) y el radio que cubre todas las pantallas.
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
        // Un cuadro o dos para que GTK y kitty terminen de repintarse debajo.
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

    // Las animaciones viven en cada ventana (hilo de render); esto solo cierra las ventanas al final.
    Timer {
        id: finishTimer
        interval: root.duration + 40
        onTriggered: root.phase = "idle"
    }

    // Si switchwall muere sin avisar, la pantalla no queda congelada.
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
                WlrLayershell.namespace: "quickshell:themeTransition"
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
                    visible: false // solo es la textura del shader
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
                    // Negativo = nada revelado todavía.
                    property real revealRadius: -feather
                    property real feather: 1.5
                    // "center": desde el centro de cada pantalla; "circle": desde el cursor (una sola onda para todas)
                    property point center: root.style === "center" ? Qt.point(width / 2, height / 2)
                        : Qt.point(root.originX - screenLoader.modelData.x, root.originY - screenLoader.modelData.y)
                    property size resolution: Qt.size(width, height)
                    // Estilos con progress 0→1 (disolver, barrido, onda, desenfoque, glitch)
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
                    // Arranca y termina suave: con OutCubic casi todo el círculo se abría en los primeros
                    // ~100 ms y entre temas parecidos no se notaba.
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

    // switchwall.sh avisa por acá (hyprctl dispatch global, ~3 ms) en vez de por IPC (~50 ms por llamada).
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
