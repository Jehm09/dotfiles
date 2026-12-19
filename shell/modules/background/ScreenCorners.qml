pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common

// Esquinas redondeadas en los bordes de cada monitor (Settings → Appearance). Cuatro ventanas chicas
// por monitor que no reciben clics; se ocultan con una ventana en pantalla completa (juegos, video).
Variants {
    model: Config.options.appearance.screenCorners ? Quickshell.screens : []

    Scope {
        id: perScreen
        required property ShellScreen modelData
        readonly property bool fullscreen: Hyprland.monitorFor(modelData)?.activeWorkspace?.hasFullscreen ?? false
        readonly property real size: Theme.s(Config.options.appearance.screenCornerRadius)

        Variants {
            model: ["topLeft", "topRight", "bottomLeft", "bottomRight"]
            PanelWindow {
                id: corner
                required property string modelData
                readonly property bool isTop: modelData.startsWith("top")
                readonly property bool isLeft: modelData.endsWith("Left")
                screen: perScreen.modelData
                visible: !perScreen.fullscreen
                anchors { top: corner.isTop; bottom: !corner.isTop; left: corner.isLeft; right: !corner.isLeft }
                implicitWidth: perScreen.size
                implicitHeight: perScreen.size
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "shell:corner"
                color: "transparent"
                mask: Region {}

                // Lo que queda fuera de un cuarto de círculo, girado según la esquina
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    rotation: corner.isTop ? (corner.isLeft ? 0 : 90) : (corner.isLeft ? 270 : 180)
                    ShapePath {
                        strokeWidth: 0
                        strokeColor: "transparent"
                        fillColor: "black"
                        startX: 0; startY: 0
                        PathLine { x: perScreen.size; y: 0 }
                        PathArc { x: 0; y: perScreen.size; radiusX: perScreen.size; radiusY: perScreen.size; direction: PathArc.Counterclockwise }
                        PathLine { x: 0; y: 0 }
                    }
                }
            }
        }
    }
}
