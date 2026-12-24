import QtQuick
import Quickshell.Widgets
import qs.common

// Your picture (Settings → Lock & login) in a circle. Without a picture, or if it fails, what goes inside shows (the initial).
// A GIF always moves, or with user.gif = "lock" only on the lock screen (lockScreen); otherwise the first frame.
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
            sourceSize.width: 256   // a full camera photo would be ~48 MB decoded
            playing: root.visible && (Config.options.user.gif === "always" || root.lockScreen)
        }
    }
}
