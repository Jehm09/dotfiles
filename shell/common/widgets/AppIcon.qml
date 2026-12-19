import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.common

// Ícono de una app. Si no hay ícono real (o la imagen falla) muestra un símbolo, nunca un ícono roto.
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
    // Pide el ícono al doble y lo reduce con mipmap: a tamaños raros (18 px) los temas dan el de 16 y se ve borroso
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
