import QtQuick
import QtQuick.Shapes

// Concave corner: the square minus the circle centered on its opposite corner. Solid at the top left, or at the top right with
// `mirrored`: it joins an edge above with a side.
Shape {
    id: root
    property real size: 0
    property color color
    property bool mirrored: false
    width: size; height: size
    preferredRendererType: Shape.CurveRenderer
    transform: Scale { origin.x: root.width / 2; xScale: root.mirrored ? -1 : 1 }
    ShapePath {
        strokeWidth: 0
        fillColor: root.color
        startX: 0; startY: 0
        PathLine { x: root.width; y: 0 }
        PathArc { x: 0; y: root.height; radiusX: root.width; radiusY: root.height; direction: PathArc.Counterclockwise }
        PathLine { x: 0; y: 0 }
    }
}
