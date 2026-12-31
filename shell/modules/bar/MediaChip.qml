import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.services
import qs.common.widgets
import qs.modules.media

// Music: shows only when something is playing (or paused). A mini disc that spins while playing, title and
// real spectrum (cava). Click: player (style in Settings → Interface → Music player).
Item {
    id: root
    readonly property string mode: Config.options.bar.mediaMode
    readonly property var player: Media.player
    readonly property bool show: !!player && mode !== "off"
    readonly property bool playing: player?.isPlaying ?? false

    // cava bars (5 groups from bass to treble)
    readonly property bool spectrum: show && Config.options.media.chipSpectrum
    readonly property var levels: spectrum ? Cava.grouped(5) : []
    readonly property string cavaKey: "chip-" + String(root)
    onSpectrumChanged: Cava.hold(cavaKey, spectrum)
    Component.onCompleted: Cava.hold(cavaKey, spectrum)
    Component.onDestruction: Cava.hold(cavaKey, false)

    implicitHeight: Theme.s(28)
    implicitWidth: show ? chip.implicitWidth : 0
    visible: implicitWidth > 0
    readonly property bool shown: show
    clip: true
    Behavior on implicitWidth { Anim { duration: Theme.ms(400) } }

    BarButton {
        id: chip
        baseColor: Theme.layer2
        padding: Theme.s(6)
        spacing: Theme.s(7)
        active: pop.open
        opacity: root.show ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.ms(250) } }

        // Mini disc with the cover art as label
        Item {
            id: disc
            width: Theme.s(20); height: width
            anchors.verticalCenter: parent.verticalCenter
            // At 30 frames/s and not with RotationAnimation: an animation redraws the bar at 144-180 Hz on each
            // monitor (~5% CPU per bar, measured) for a 20 px disc; this way ~1%
            Timer {
                interval: 33; repeat: true
                running: root.playing && root.visible && !Theme.reduceMotion
                onTriggered: disc.rotation = (disc.rotation + 2) % 360
            }
            Rectangle {
                anchors.fill: parent; radius: width / 2
                color: Qt.darker(Theme.bg, 1.15)
                border.width: 1; border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
            }
            ClippingRectangle {
                anchors.centerIn: parent
                width: Theme.s(10); height: width; radius: width / 2
                color: Theme.primary
                Image { anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 64 }
            }
        }
        LiveBadge { visible: Media.live; small: true; anchors.verticalCenter: parent.verticalCenter }
        Label {
            visible: root.mode === "chip"
            text: [root.player?.trackTitle, root.player?.trackArtist].filter(Boolean).join(" · ")
            color: Theme.textHi
            width: Math.min(implicitWidth, Theme.s(200))
            anchors.verticalCenter: parent.verticalCenter
        }
        Row {
            visible: root.spectrum
            spacing: Theme.s(2)
            height: Theme.s(14)
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    y: Theme.s(14) - height
                    width: Theme.s(3); radius: Theme.s(1)
                    color: Theme.primary
                    height: Math.max(Theme.s(2), (root.levels[index] ?? 0) * parent.height)
                }
            }
        }
        onClicked: pop.open = !pop.open
    }

    readonly property string popupStyle: Config.options.media.popupStyle
    BarPopup {
        id: pop
        anchorItem: root
        centered: true
        padding: root.popupStyle === "ambient" ? 0 : Theme.s(12)
        lazyContent: Component {
            PlayerCard {
                width: Theme.s(340)
                style: root.popupStyle
                full: true
                framed: false
                pad: root.popupStyle === "ambient" ? Theme.s(14) : 0
                active: pop.open
            }
        }
    }
}
