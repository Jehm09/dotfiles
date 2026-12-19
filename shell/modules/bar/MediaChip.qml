import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.common
import qs.services
import qs.common.widgets

// Música: aparece solo si hay algo sonando (o en pausa). Clic: reproductor completo.
Item {
    id: root
    readonly property string mode: Config.options.bar.mediaMode
    readonly property var player: Media.player
    readonly property bool show: !!player && mode !== "off"

    implicitHeight: Theme.s(28)
    implicitWidth: show ? chip.implicitWidth : 0
    visible: implicitWidth > 0
    readonly property bool shown: show
    clip: true
    Behavior on implicitWidth { Anim { duration: 400 } }

    BarButton {
        id: chip
        baseColor: Theme.layer2
        padding: Theme.s(8)
        spacing: Theme.s(7)
        active: pop.open
        opacity: root.show ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }

        ClippingRectangle {
            visible: root.mode === "chip"
            width: Theme.s(18); height: Theme.s(18); radius: Theme.s(4)
            color: Theme.layer3
            anchors.verticalCenter: parent.verticalCenter
            Image { anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
        }
        // Barras de ecualizador: se mueven solo mientras suena
        Row {
            spacing: Theme.s(2)
            height: Theme.s(11)
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: Theme.s(2); radius: Theme.s(1)
                    color: Theme.primary
                    anchors.bottom: parent.bottom
                    height: Theme.s(3)
                    SequentialAnimation on height {
                        running: root.player?.isPlaying ?? false
                        loops: Animation.Infinite
                        PauseAnimation { duration: index * 160 }
                        NumberAnimation { to: 11; duration: 420; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 3; duration: 420; easing.type: Easing.InOutSine }
                    }
                }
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
        onClicked: pop.open = !pop.open
    }

    // Reproductor (como el mockup): de dónde suena y a qué salida, carátula, título, progreso con perilla
    // para saltar, tiempos y controles con aleatorio y repetir
    function time(sec) { sec = Math.max(0, Math.floor(sec)); return `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, "0")}`; }
    readonly property real length: Media.trackLength(player)
    // Algunas apps (YouTube Music) siguen contando después del final o al cambiar de tema: nunca más que la duración
    function pos() { const p = root.player?.position ?? 0; return root.length > 0 ? Math.min(p, root.length) : p; }

    BarPopup {
        id: pop
        anchorItem: root
        centered: true
        padding: Theme.s(12)
        lazyContent: Component {
            Column {
                width: Theme.s(306)
                spacing: 0
                // Origen y salida
                Row {
                    width: parent.width
                    spacing: Theme.s(6)
                    bottomPadding: Theme.s(10)
                    Icon { text: "music_note"; size: Theme.s(14); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    Label { id: srcName; text: root.player?.identity ?? ""; font.pixelSize: Theme.s(11); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width / 2 - Theme.s(20)) }
                    Item { width: parent.width - srcName.width - outName.width - Theme.s(14) * 2 - Theme.s(6) * 4; height: 1 }
                    Icon { text: "devices"; size: Theme.s(15); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    Label { id: outName; text: Audio.sink?.description || Audio.sink?.nickname || ""; font.pixelSize: Theme.s(11); color: Theme.textDim
                        anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width / 2 - Theme.s(20)) }
                }
                Row {
                    width: parent.width
                    spacing: Theme.s(12)
                    ClippingRectangle {
                        width: Theme.s(56); height: Theme.s(56); radius: Theme.s(8)
                        color: Theme.layer3
                        Image { anchors.fill: parent; source: root.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        Icon { anchors.centerIn: parent; visible: !root.player?.trackArtUrl; text: "music_note"; color: Theme.textDim }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Theme.s(68)
                        Label { width: parent.width; text: root.player?.trackTitle ?? ""; color: Theme.textHi; font.pixelSize: Theme.s(14); font.weight: Font.Medium }
                        Label { width: parent.width; text: [root.player?.trackArtist, root.player?.trackAlbum].filter(Boolean).join(" · "); color: Theme.textDim }
                    }
                }
                LiveBadge { visible: Media.live; y: Theme.s(14) }
                Item { visible: Media.live; width: 1; height: Theme.s(18) }
                // Progreso: clic o arrastre para saltar (si el reproductor lo permite)
                Item {
                    id: prog
                    visible: !Media.live
                    width: parent.width; height: Theme.s(24)
                    property real dragPos: -1
                    readonly property real frac: root.length > 0 ? Math.min(1, (dragPos >= 0 ? dragPos : root.pos()) / root.length) : 0
                    Rectangle {
                        id: progTrack
                        anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: Theme.s(2)
                        width: parent.width; height: Theme.s(4); radius: height / 2; color: Theme.layer4
                        Rectangle { width: parent.width * prog.frac; height: parent.height; radius: parent.radius; color: Theme.primary }
                        Rectangle { x: parent.width * prog.frac - width / 2; anchors.verticalCenter: parent.verticalCenter
                            width: progMouse.containsMouse || progMouse.pressed ? Theme.s(12) : Theme.s(10); height: width; radius: width / 2; color: Theme.textHi
                            Behavior on width { Anim { duration: 120 } } }
                    }
                    MouseArea {
                        id: progMouse
                        anchors.fill: parent
                        enabled: (root.player?.canSeek ?? false) && root.length > 0
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        function at(x) { return Math.max(0, Math.min(1, x / width)) * root.length; }
                        onPressed: m => prog.dragPos = at(m.x)
                        onPositionChanged: m => { if (pressed) prog.dragPos = at(m.x); }
                        onReleased: { if (root.player) root.player.position = prog.dragPos; prog.dragPos = -1; }
                    }
                }
                Item {
                    visible: !Media.live
                    width: parent.width; height: Theme.s(16)
                    Label { text: root.time(prog.dragPos >= 0 ? prog.dragPos : root.pos()); font.pixelSize: Theme.s(11); color: Theme.textDim }
                    Label { anchors.right: parent.right; text: root.time(root.length); font.pixelSize: Theme.s(11); color: Theme.textDim }
                }
                Timer { running: pop.open && (root.player?.isPlaying ?? false); interval: 1000; repeat: true; onTriggered: root.player.positionChanged() }
                Row {
                    id: ctl
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: Theme.s(8)
                    spacing: Theme.s(8)
                    readonly property bool shuffleOn: root.player?.shuffle ?? false
                    readonly property int loop: root.player?.loopState ?? MprisLoopState.None
                    BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); enabled: root.player?.shuffleSupported ?? false; opacity: enabled ? 1 : 0.4
                        tooltip: "Shuffle"
                        Icon { text: "shuffle"; size: Theme.s(20); color: ctl.shuffleOn ? Theme.primary : Theme.text }
                        onClicked: root.player.shuffle = !root.player.shuffle }
                    BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); enabled: root.player?.canGoPrevious ?? true
                        Icon { text: "skip_previous"; fill: true; size: Theme.s(20) } onClicked: root.player?.previous() }
                    BarButton {
                        implicitWidth: Theme.s(44); implicitHeight: Theme.s(36); baseColor: Theme.primary
                        Icon { text: root.player?.isPlaying ? "pause" : "play_arrow"; fill: true; size: Theme.s(20); color: Theme.onPrimary }
                        onClicked: root.player?.togglePlaying()
                    }
                    BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); enabled: root.player?.canGoNext ?? true
                        Icon { text: "skip_next"; fill: true; size: Theme.s(20) } onClicked: root.player?.next() }
                    BarButton { id: loopBtn; implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); enabled: root.player?.loopSupported ?? false; opacity: enabled ? 1 : 0.4
                        tooltip: "Repeat"
                        Icon { text: ctl.loop === MprisLoopState.Track ? "repeat_one" : "repeat"; size: Theme.s(20)
                            color: ctl.loop !== MprisLoopState.None ? Theme.primary : Theme.text }
                        // Sin repetir → lista → canción → sin repetir
                        onClicked: root.player.loopState = ctl.loop === MprisLoopState.None ? MprisLoopState.Playlist
                            : ctl.loop === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None }
                }
            }
        }
    }
}
