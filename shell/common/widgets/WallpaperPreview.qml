import QtQuick
import qs.common
import qs.services

// The current wallpaper; with a different one per monitor, a slice of each in monitor order (matugen takes
// colors from that same combined image). With `output`, only that monitor's.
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
                    // The last chosen one already has its thumbnail (preview.txt); the others, the freedesktop one,
                    // otherwise the original scaled down (or its resized copy, if huge)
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
