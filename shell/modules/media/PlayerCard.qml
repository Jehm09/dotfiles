pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.common
import qs.common.widgets
import qs.services

// Player with three styles: "vinyl" (the cover is a disc that spins while playing),
// "spectrum" (cava bars below) and "ambient" (blurred cover in the background, the art pulses with the
// bass). Used by the sidebar card and the bar window; `full` adds where it plays from and to which output.
Item {
    id: root
    property var player: Media.player
    property string style: "vinyl"
    // Visible: the progress clock, the disc and cava run
    property bool active: true
    property bool full: false
    // Own card background (the bar window already has its own)
    property bool framed: true
    property real pad: Theme.s(12)
    property real radius: Theme.radiusCard
    property color baseColor: Theme.layer2

    readonly property bool playing: player?.isPlaying ?? false
    readonly property bool live: Media.isLive(player)
    readonly property real length: Media.trackLength(player)
    readonly property string art: player?.trackArtUrl ?? ""
    readonly property bool spectrum: style === "spectrum"
    readonly property bool ambient: style === "ambient"
    // Some apps keep counting after the end: never more than the length
    function pos(): real { const p = player?.position ?? 0; return length > 0 ? Math.min(p, length) : p; }
    function time(sec: real): string { sec = Math.max(0, Math.floor(sec)); return `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, "0")}`; }

    implicitWidth: Theme.s(340)
    implicitHeight: body.implicitHeight + pad + (spectrum ? 0 : pad)

    Timer { running: root.active && root.playing; interval: 1000; repeat: true; onTriggered: root.player.positionChanged() }

    // cava only for the styles that draw it and while visible
    readonly property string cavaKey: "player-" + String(root)
    readonly property bool wantsCava: active && (spectrum || ambient)
    onWantsCavaChanged: Cava.hold(cavaKey, wantsCava)
    Component.onCompleted: Cava.hold(cavaKey, wantsCava)
    Component.onDestruction: Cava.hold(cavaKey, false)

    // ── Fondos ──
    Rectangle {
        anchors.fill: parent
        visible: root.framed && !root.ambient
        radius: root.radius
        color: root.baseColor
        border.width: 1; border.color: Theme.line
    }
    ClippingRectangle {
        id: ambientBg
        anchors.fill: parent
        visible: root.ambient
        radius: root.radius
        color: Theme.layer1
        Image {
            id: ambientArt
            anchors { fill: parent; margins: -Theme.s(30) }
            source: root.art
            sourceSize.width: 160
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        MultiEffect {
            anchors.fill: ambientArt
            source: ambientArt
            visible: root.ambient && root.art !== ""
            blurEnabled: true; blur: 1; blurMax: 48
            saturation: 0.3
            opacity: 0.6
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.9) }
                GradientStop { position: 1; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.5) }
            }
        }
        Rectangle { anchors.fill: parent; visible: root.framed; radius: ambientBg.radius; color: "transparent"; border.width: 1; border.color: Theme.line }
    }

    Column {
        id: body
        x: root.pad; y: root.pad
        width: root.width - root.pad * 2
        spacing: Theme.s(10)

        // Where it plays from and to which output
        Row {
            visible: root.full
            width: parent.width
            spacing: Theme.s(6)
            Icon { text: "music_note"; size: Theme.s(14); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
            Label { id: srcName; text: root.player?.identity ?? ""; font.pixelSize: Theme.s(11); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width / 2 - Theme.s(20)) }
            Item { width: parent.width - srcName.width - outName.width - Theme.s(14) * 2 - Theme.s(6) * 4; height: 1 }
            Icon { text: "devices"; size: Theme.s(15); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
            Label { id: outName; text: Audio.sink?.description || Audio.sink?.nickname || ""; font.pixelSize: Theme.s(11); color: Theme.textDim
                anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width / 2 - Theme.s(20)) }
        }

        // ── Spectrum: small cover, title and controls in a row; progress and bars below ──
        Item {
            visible: root.spectrum
            width: parent.width
            height: Theme.s(56)
            Cover { id: smallCover; card: root; size: Theme.s(56); anchors.verticalCenter: parent.verticalCenter }
            TrackText {
                card: root
                anchors { left: smallCover.right; leftMargin: Theme.s(12); right: topControls.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            }
            Controls { id: topControls; card: root; anchors { right: parent.right; verticalCenter: parent.verticalCenter } }
        }
        Column {
            visible: root.spectrum
            width: parent.width
            spacing: Theme.s(2)
            LiveBadge { visible: root.live; small: true }
            Seek { visible: !root.live; card: root; width: parent.width }
            Item {
                visible: root.full && !root.live
                width: parent.width; height: Theme.s(28)
                Label { anchors.verticalCenter: parent.verticalCenter; text: root.time(root.pos()); font.pixelSize: Theme.s(11); color: Theme.textDim; font.family: Theme.fontMono }
                Row {
                    anchors.centerIn: parent
                    spacing: Theme.s(4)
                    ShuffleButton { card: root }
                    RepeatButton { card: root }
                }
                Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: root.time(root.length); font.pixelSize: Theme.s(11); color: Theme.textDim; font.family: Theme.fontMono }
            }
        }
        Spectrum { visible: root.spectrum; width: parent.width; height: Theme.s(52) }

        // ── Vinyl and ambient: big cover on the left, everything else on the right ──
        Item {
            visible: !root.spectrum
            width: parent.width
            height: Math.max(bigCover.height, info.implicitHeight)
            Item {
                id: bigCover
                width: root.ambient ? Theme.s(root.full ? 112 : 104) : Theme.s(root.full ? 104 : 96)
                height: width
                anchors.verticalCenter: parent.verticalCenter
                Vinyl { visible: !root.ambient; card: root; anchors.fill: parent }
                Cover {
                    visible: root.ambient
                    card: root; size: parent.width; radius: Theme.s(14)
                    // Pulses with the bass
                    scale: 1 + Cava.bass * 0.04
                    layer.enabled: root.ambient && root.active
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Theme.primary
                        shadowBlur: 0.4 + Cava.bass * 0.6
                        shadowOpacity: 0.15 + Cava.bass * 0.5
                    }
                }
            }
            Column {
                id: info
                anchors { left: bigCover.right; leftMargin: Theme.s(16); right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(2)
                TrackText { card: root; width: parent.width; big: root.ambient }
                Item { width: 1; height: Theme.s(4) }
                LiveBadge { visible: root.live; small: true }
                Seek { visible: !root.live; card: root; width: parent.width; thin: root.ambient }
                Item {
                    visible: !root.live
                    width: parent.width; height: Theme.s(14)
                    Label { text: root.time(root.pos()); font.pixelSize: Theme.s(11); color: Theme.textDim; font.family: Theme.fontMono }
                    Label { anchors.right: parent.right; text: root.time(root.length); font.pixelSize: Theme.s(11); color: Theme.textDim; font.family: Theme.fontMono }
                }
                Item { width: 1; height: Theme.s(4) }
                Controls { card: root; extras: !root.ambient || root.full; spread: true; width: parent.width }
            }
        }
    }

    // ── Piezas ──
    component TrackText: Column {
        property Item card
        property bool big: false
        spacing: Theme.s(1)
        Label { width: parent.width; text: card.player?.trackTitle ?? ""; color: Theme.textHi; font.pixelSize: Theme.s(big ? 16 : 14); font.weight: Font.DemiBold }
        Label {
            width: parent.width
            text: [card.player?.trackArtist, card.full ? card.player?.trackAlbum : card.player?.identity].filter(Boolean).join(" · ")
            color: Theme.textDim; font.pixelSize: Theme.s(12)
        }
    }

    component Cover: ClippingRectangle {
        id: cover
        property Item card
        property real size: Theme.s(56)
        width: size; height: size
        radius: Theme.s(8)
        color: Theme.layer3
        Icon { anchors.centerIn: parent; visible: !cover.card.art; text: "music_note"; color: Theme.textDim; size: cover.size * 0.4 }
        Image { anchors.fill: parent; source: cover.card.art; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 256 }
    }

    // Disc: grooves, the cover art as label and a fixed shine on top (the shine doesn't spin, the disc does)
    component Vinyl: Item {
        id: vinyl
        property Item card
        Item {
            id: disc
            anchors.fill: parent
            RotationAnimation on rotation {
                from: 0; to: 360; duration: 6000
                loops: Animation.Infinite
                running: true
                paused: !vinyl.card.playing || !vinyl.card.active || Theme.reduceMotion
            }
            Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.darker(Theme.bg, 1.15) }
            Repeater {
                model: 6
                Rectangle {
                    required property int index
                    anchors.centerIn: parent
                    width: disc.width * (0.94 - index * 0.075); height: width; radius: width / 2
                    color: "transparent"
                    border.width: 1; border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                }
            }
            ClippingRectangle {
                anchors.centerIn: parent
                width: disc.width * 0.46; height: width; radius: width / 2
                color: Theme.primaryContainer
                Image { anchors.fill: parent; source: vinyl.card.art; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 128 }
            }
            Rectangle { anchors.centerIn: parent; width: Theme.s(7); height: width; radius: width / 2; color: Theme.layer2 }
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"
                fillGradient: ConicalGradient {
                    centerX: vinyl.width / 2; centerY: vinyl.height / 2; angle: 60
                    GradientStop { position: 0.00; color: "transparent" }
                    GradientStop { position: 0.10; color: Qt.rgba(1, 1, 1, 0.07) }
                    GradientStop { position: 0.20; color: "transparent" }
                    GradientStop { position: 0.50; color: "transparent" }
                    GradientStop { position: 0.60; color: Qt.rgba(1, 1, 1, 0.05) }
                    GradientStop { position: 0.70; color: "transparent" }
                }
                PathAngleArc { centerX: vinyl.width / 2; centerY: vinyl.height / 2; radiusX: vinyl.width / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            }
        }
        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border.width: 1; border.color: Theme.line }
    }

    // Progress: click or drag to seek (if the player allows it)
    component Seek: Item {
        id: seek
        property Item card
        property bool thin: false
        property real dragPos: -1
        readonly property real frac: card.length > 0 ? Math.min(1, (dragPos >= 0 ? dragPos : card.pos()) / card.length) : 0
        height: Theme.s(16)
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: Theme.s(seek.thin ? 3 : 4); radius: height / 2
            color: seek.thin ? Qt.rgba(Theme.textHi.r, Theme.textHi.g, Theme.textHi.b, 0.15) : Theme.layer4
            Rectangle { width: parent.width * seek.frac; height: parent.height; radius: parent.radius; color: seek.thin ? Theme.textHi : Theme.primary }
            Rectangle {
                visible: !seek.thin || seekMouse.containsMouse || seekMouse.pressed
                x: parent.width * seek.frac - width / 2; anchors.verticalCenter: parent.verticalCenter
                width: seekMouse.containsMouse || seekMouse.pressed ? Theme.s(12) : Theme.s(10); height: width; radius: width / 2
                color: seek.thin ? Theme.textHi : Theme.primary
                Behavior on width { Anim { duration: 120 } }
            }
        }
        MouseArea {
            id: seekMouse
            anchors.fill: parent
            enabled: (seek.card.player?.canSeek ?? false) && seek.card.length > 0
            hoverEnabled: true
            preventStealing: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            function at(x: real): real { return Math.max(0, Math.min(1, x / width)) * seek.card.length; }
            onPressed: m => seek.dragPos = at(m.x)
            onPositionChanged: m => { if (pressed) seek.dragPos = at(m.x); }
            onReleased: { if (seek.card.player) seek.card.player.position = seek.dragPos; seek.dragPos = -1; }
        }
    }

    component Controls: Row {
        id: ctl
        property Item card
        property bool extras: false
        // Spread across the width (with width set)
        property bool spread: false
        readonly property int count: extras ? 5 : 3
        spacing: spread ? Math.max(Theme.s(2), (width - (extras ? Theme.s(32) * 4 + Theme.s(44) : Theme.s(34) * 2 + Theme.s(44))) / (count - 1)) : Theme.s(2)
        ShuffleButton { visible: ctl.extras; card: ctl.card }
        BarButton { implicitWidth: Theme.s(ctl.extras ? 32 : 34); implicitHeight: Theme.s(34); enabled: ctl.card.player?.canGoPrevious ?? true
            Icon { text: "skip_previous"; fill: true; size: Theme.s(20) } onClicked: ctl.card.player?.previous() }
        BarButton {
            implicitWidth: Theme.s(44); implicitHeight: Theme.s(36); baseColor: Theme.primary
            Icon { text: ctl.card.playing ? "pause" : "play_arrow"; fill: true; size: Theme.s(20); color: Theme.textOnPrimary }
            onClicked: ctl.card.player?.togglePlaying()
        }
        BarButton { implicitWidth: Theme.s(ctl.extras ? 32 : 34); implicitHeight: Theme.s(34); enabled: ctl.card.player?.canGoNext ?? true
            Icon { text: "skip_next"; fill: true; size: Theme.s(20) } onClicked: ctl.card.player?.next() }
        RepeatButton { visible: ctl.extras; card: ctl.card }
    }

    component ShuffleButton: BarButton {
        id: shuffleBtn
        property Item card
        readonly property bool on: card.player?.shuffle ?? false
        implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
        anchors.verticalCenter: parent?.verticalCenter
        enabled: card.player?.shuffleSupported ?? false
        opacity: enabled ? 1 : 0.4
        tooltip: "Shuffle"
        Icon { text: "shuffle"; size: Theme.s(18); color: shuffleBtn.on ? Theme.primary : Theme.text }
        onClicked: card.player.shuffle = !card.player.shuffle
    }

    // No repeat → playlist → track → no repeat
    component RepeatButton: BarButton {
        id: repeatBtn
        property Item card
        readonly property int loop: card.player?.loopState ?? MprisLoopState.None
        implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
        anchors.verticalCenter: parent?.verticalCenter
        enabled: card.player?.loopSupported ?? false
        opacity: enabled ? 1 : 0.4
        tooltip: "Repeat"
        Icon { text: repeatBtn.loop === MprisLoopState.Track ? "repeat_one" : "repeat"; size: Theme.s(18)
            color: repeatBtn.loop !== MprisLoopState.None ? Theme.primary : Theme.text }
        onClicked: card.player.loopState = loop === MprisLoopState.None ? MprisLoopState.Playlist
            : loop === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
    }

    // cava bars against the bottom edge; they fade toward the top
    component Spectrum: Row {
        id: spec
        spacing: Theme.s(3)
        Repeater {
            model: Cava.bars
            Rectangle {
                required property int index
                y: spec.height - height
                width: (spec.width - spec.spacing * (Cava.bars - 1)) / Cava.bars
                height: Math.max(Theme.s(3), (Cava.values[index] ?? 0) * spec.height)
                topLeftRadius: Math.min(width / 2, Theme.s(3)); topRightRadius: topLeftRadius
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.35) }
                    GradientStop { position: 1; color: Theme.primary }
                }
            }
        }
    }
}
