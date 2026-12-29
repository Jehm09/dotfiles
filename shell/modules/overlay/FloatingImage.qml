import QtQuick
import qs.common
import qs.common.widgets

// A loose image or GIF on screen (a link or a file, in Settings → Interface → Game bar).
Item {
    id: root
    // Empty = the repo's default image
    readonly property string source: Config.options.overlay.image || Paths.defaultGif
    readonly property bool ready: image.status === AnimatedImage.Ready
    readonly property real naturalWidth: ready ? image.implicitWidth : 0
    implicitWidth: ready ? Math.max(Theme.s(60), image.implicitWidth * Config.options.overlay.imageScale) : Theme.s(240)
    implicitHeight: ready ? Math.max(Theme.s(60), image.implicitHeight * Config.options.overlay.imageScale) : Theme.s(80)

    AnimatedImage {
        id: image
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        source: !root.source ? "" : root.source.startsWith("/") ? "file://" + root.source : root.source
        playing: root.visible
        asynchronous: true
        cache: false      // see DesktopImages: with cache a long GIF keeps all its frames in RAM
        smooth: true
        mipmap: true
    }
    Label {
        visible: !root.ready
        anchors.centerIn: parent
        width: parent.width - Theme.s(16)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        text: image.status === AnimatedImage.Error ? "Couldn't load the image" : "Loading…"
        color: Theme.textDim
    }
}
