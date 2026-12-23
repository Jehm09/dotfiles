import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import "../themeTransition/transitions.js" as Transitions

// Fondo de pantalla de cada monitor (el que elige switchwall.sh) y el reloj del escritorio.
// Al cambiar de fondo el anterior se va con la transición elegida en Settings → Themes.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property ShellScreen modelData
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "shell:background"
        color: isVideo ? "transparent" : Theme.bg

        readonly property string path: IiConfig.displayFor(modelData.name)
        // Los fondos de video los dibuja mpvpaper (los arranca switchwall.sh); acá solo se deja ver
        readonly property bool isVideo: /\.(mp4|webm|mkv|mov|avi)$/i.test(path)
        readonly property url source: path && !isVideo ? "file://" + path : ""

        property Image front: imgA
        onSourceChanged: {
            const back = front === imgA ? imgB : imgA;
            if (style === "circle") cursorProc.running = true;
            back.source = source;
        }

        Component.onCompleted: if (source != "") imgB.source = source

        // Mismo estilo que la transición de colores (Settings → Themes → Transition). Si los colores
        // salen del fondo, switchwall congela la pantalla y esto queda tapado por ThemeTransition.
        readonly property string style: IiConfig.transition
        readonly property int duration: Math.round(IiConfig.transitionMs * (style === "fade" ? 0.6 : 1))
        property point origin: Qt.point(width / 2, height / 2)
        Process {
            id: cursorProc
            command: ["hyprctl", "cursorpos", "-j"]
            stdout: StdioCollector {
                onStreamFinished: { try { const p = JSON.parse(text); win.origin = Qt.point(p.x - win.modelData.x, p.y - win.modelData.y); } catch (e) {} }
            }
        }

        component Wall: Image {
            id: wall
            property real progress: 0
            property bool leaving: false
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            // Decodificado al tamaño exacto de la pantalla: se dibuja 1:1, sin mipmaps. El 1.25× de end-4 era para su
            // parallax (acá no hay) y costaba ~28 MB de RAM por monitor en vez de ~14
            sourceSize: Qt.size(win.modelData.width, win.modelData.height)
            opacity: 0
            Behavior on opacity { enabled: win.style === "fade"; NumberAnimation { duration: win.duration; easing.type: Easing.InOutQuad } }
            // El fondo anterior se va con el shader del estilo, encima del nuevo
            layer.enabled: leaving
            layer.effect: ShaderEffect {
                readonly property point c: win.style === "center" ? Qt.point(width / 2, height / 2) : win.origin
                readonly property real maxR: Math.max(Math.hypot(c.x, c.y), Math.hypot(width - c.x, c.y), Math.hypot(c.x, height - c.y), Math.hypot(width - c.x, height - c.y))
                property real progress: wall.progress
                property real cell: 24
                property real feather: 1.5
                property point center: c
                property real revealRadius: -feather + progress * (maxR + 2 * feather)
                property size resolution: Qt.size(width, height)
                readonly property var bounds: Transitions.screensBounds(Quickshell.screens)
                property size offset: Qt.size(win.modelData.x - bounds.x, win.modelData.y - bounds.y)
                property size extent: Qt.size(bounds.width, bounds.height)
                fragmentShader: Qt.resolvedUrl("../themeTransition/" + Transitions.shaderFor(win.style))
            }
            onStatusChanged: {
                if (status !== Image.Ready || wall === win.front) return;
                const old = win.front;
                win.front = wall;
                if (win.style === "fade" || old.status !== Image.Ready) {
                    wall.z = 1; old.z = 0;
                    wall.opacity = 1;
                    fadeOld.target = old;
                    fadeOld.restart();
                    return;
                }
                wall.z = 0; old.z = 1;
                wall.opacity = 1;
                if (win.style === "none") { old.opacity = 0; old.source = ""; return; }
                leaveAnim.stop();
                old.leaving = true;
                leaveAnim.target = old;
                leaveAnim.start();
            }
        }
        Wall { id: imgA }
        Wall { id: imgB }
        Timer { id: fadeOld; property Image target; interval: win.duration + 50; onTriggered: { target.opacity = 0; target.source = ""; } }
        SequentialAnimation {
            id: leaveAnim
            property Image target
            NumberAnimation { target: leaveAnim.target; property: "progress"; from: 0; to: 1; duration: win.duration
                easing.type: Transitions.usesRadius(win.style) ? Easing.InOutCubic : Easing.InOutQuad }
            ScriptAction { script: { const t = leaveAnim.target; t.leaving = false; t.opacity = 0; t.source = ""; t.progress = 0; } }
        }

        DesktopImages {
            z: 1
            anchors.fill: parent
            screenName: win.modelData.name
        }
        DesktopClock {
            z: 2
            screenName: win.modelData.name
            visible: onDesktop
            backdrop: win.front
        }
    }
}
