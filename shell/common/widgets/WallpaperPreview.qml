import QtQuick
import qs.common
import qs.services

// El fondo actual; con uno distinto por monitor, un trozo de cada uno en el orden de los monitores (de esa misma
// unión saca matugen los colores). Con `output`, solo el de ese monitor.
Item {
    id: root
    property int sourceWidth: Theme.s(480)
    property string output: ""
    readonly property var paths: output ? [IiConfig.wallpaperFor(output)].filter(p => p) : IiConfig.wallpapers

    Row {
        anchors.fill: parent
        Repeater {
            model: root.paths
            Item {
                id: part
                required property string modelData
                required property int index
                width: root.width / Math.max(1, root.paths.length)
                height: root.height
                clip: true
                Image {
                    anchors.fill: parent
                    // El último elegido ya tiene su miniatura (preview.txt); los otros, la freedesktop y si no existe
                    // el original reducido (o su copia ajustada, si es enorme)
                    property bool full: false
                    source: full ? Paths.fileUrl(IiConfig.display(part.modelData))
                        : part.modelData === IiConfig.wallpaperPath ? IiConfig.wallpaperThumb : Paths.thumbnail(part.modelData)
                    sourceSize.width: Math.round(root.sourceWidth / Math.max(1, root.paths.length))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    onStatusChanged: if (status === Image.Error && !full) full = true
                }
                Rectangle { visible: part.index > 0; width: Theme.s(2); height: parent.height; color: Theme.bg; opacity: 0.85 }
            }
        }
    }
}
