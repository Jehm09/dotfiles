import QtQuick
import Quickshell.Widgets
import qs.common

// Tu foto (Settings → Lock & login) en un círculo. Sin foto, o si no carga, se ve lo que va adentro (la inicial).
// Un GIF se mueve siempre, o con user.gif = "lock" solo en la pantalla de bloqueo (lockScreen); si no, primer cuadro.
Item {
    id: root
    default property alias fallback: holder.data
    property bool lockScreen: false
    property string picture: Config.options.user.picture
    readonly property bool hasPicture: picture !== "" && img.status !== Image.Error

    Item { id: holder; anchors.fill: parent; visible: !root.hasPicture }
    ClippingRectangle {
        anchors.fill: parent
        visible: root.hasPicture
        radius: width / 2; color: Theme.layer3
        AnimatedImage {
            id: img
            anchors.fill: parent
            source: root.picture ? "file://" + root.picture : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true; cache: false; smooth: true; mipmap: true
            sourceSize.width: 256   // una foto de cámara entera serían ~48 MB decodificada
            playing: root.visible && (Config.options.user.gif === "always" || root.lockScreen)
        }
    }
}
