import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.common

// An app's icon. Without a real icon (or if the image fails) it shows a symbol, never a broken icon.
Item {
    id: root
    property string source
    property string fallback: "apps"
    property real size: Theme.s(16)
    property bool monochrome: false
    property color tint: Theme.text
    implicitWidth: size
    implicitHeight: size

    readonly property bool hasImage: source !== "" && image.status !== Image.Error

    IconImage {
        id: image
        anchors.fill: parent
        source: root.source
        asynchronous: true
        mipmap: true
        visible: root.hasImage && !root.monochrome
    }
    // Asks for the icon at double size and mipmaps it down: at odd sizes (18 px) themes give the 16 one and it looks blurry
    Binding { target: image.backer; property: "sourceSize"; value: Qt.size(root.size * 2, root.size * 2) }
    MultiEffect {
        anchors.fill: image
        source: image
        visible: root.hasImage && root.monochrome
        colorization: 1
        colorizationColor: root.tint
        brightness: 0.4
    }
    Icon {
        anchors.centerIn: parent
        visible: !root.hasImage
        text: root.fallback
        size: root.size
        color: root.tint
    }
}
