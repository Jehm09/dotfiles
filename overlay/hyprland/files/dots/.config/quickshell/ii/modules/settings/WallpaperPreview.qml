import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Fondo actual para Settings. Con fondos distintos por monitor muestra un trozo de cada uno, en el orden en que
// están los monitores, para que se note que hay más de uno.
Item {
    id: root
    property string source // con un solo fondo (puede ser su miniatura)
    property real radius: Appearance.rounding.small

    readonly property var monitorPaths: Quickshell.screens.slice().sort((a, b) => a.x - b.x)
        .map(screen => Wallpapers.wallpaperFor(screen.name))
    readonly property bool split: monitorPaths.some(path => path !== monitorPaths[0])

    layer.enabled: true
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.width
            height: root.height
            radius: root.radius
        }
    }

    StyledImage {
        visible: !root.split
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        source: root.split ? "" : root.source
        cache: false
    }

    Row {
        id: splitRow
        visible: root.split
        anchors.fill: parent
        spacing: 2
        Repeater {
            model: root.split ? root.monitorPaths : []
            delegate: StyledImage {
                required property string modelData
                width: (splitRow.width - splitRow.spacing * (root.monitorPaths.length - 1)) / root.monitorPaths.length
                height: splitRow.height
                fillMode: Image.PreserveAspectCrop
                source: modelData
                cache: false
            }
        }
    }
}
