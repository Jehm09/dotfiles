import QtQuick
import qs.common

Text {
    font.family: Theme.font
    font.pixelSize: Theme.textSize
    font.features: ({ "tnum": 1 })
    color: Theme.text
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
}
