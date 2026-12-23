pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.common
import qs.common.widgets
import qs.services

// Controles de música (Super+M): una tarjeta por reproductor, arriba al centro bajo la barra.
Scope {
    FocusedScreen { id: fs; shown: GlobalState.mediaOpen }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            // Abierto y ya creado (para que las animaciones de entrada corran al crearse)
            property bool ready: false
            readonly property bool open: GlobalState.mediaOpen && ready
            Component.onCompleted: ready = true
            screen: fs.screen
            anchors.top: true
            margins.top: Theme.s(Config.options.bar.height) + Theme.s(8)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "shell:media"
            WlrLayershell.keyboardFocus: GlobalState.mediaOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"
            implicitWidth: Theme.s(480)
            implicitHeight: column.height + Theme.s(16)

            HyprlandFocusGrab {
                windows: [win]
                active: GlobalState.mediaOpen
                onCleared: GlobalState.mediaOpen = false
            }

            function fmt(sec) {
                if (!isFinite(sec) || sec < 0) return "0:00";
                const m = Math.floor(sec / 60), s = Math.floor(sec % 60);
                return m + ":" + (s < 10 ? "0" : "") + s;
            }

            Column {
                id: column
                width: parent.width
                spacing: Theme.s(8)
                focus: win.open
                Keys.onEscapePressed: GlobalState.mediaOpen = false
                Keys.onSpacePressed: Media.player?.togglePlaying()
                opacity: win.open ? 1 : 0
                y: win.open || Theme.reduceMotion ? 0 : -Theme.s(12)
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Behavior on y { Anim { duration: 300 } }

                Rectangle {
                    visible: !Mpris.players.values.some(p => p.trackTitle)
                    width: parent.width; height: Theme.s(64)
                    radius: Theme.radiusCard
                    color: Theme.layer1
                    border.width: 1; border.color: Theme.line
                    Row {
                        anchors.centerIn: parent
                        spacing: Theme.s(8)
                        Icon { text: "music_off"; color: Theme.textDim }
                        Label { text: "Nothing playing"; color: Theme.textDim }
                    }
                }

                Repeater {
                    // Sin los reproductores vacíos (pestañas de navegador sin nada)
                    model: Mpris.players.values.filter(p => p.trackTitle)
                    delegate: Rectangle {
                        id: card
                        required property MprisPlayer modelData
                        readonly property MprisPlayer p: modelData
                        width: column.width
                        height: Theme.s(132)
                        radius: Theme.radiusCard
                        color: Theme.layer1
                        border.width: 1
                        border.color: p === Media.player ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.4) : Theme.line
                        clip: true

                        // Fondo: la carátula muy difuminada
                        Image {
                            anchors.fill: parent
                            source: card.p.trackArtUrl ?? ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 256   // una carátula de YouTube viene a 1280 px; de fondo tenue no hace falta más
                            opacity: 0.12
                        }

                        ClippingRectangle {
                            id: art
                            x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter
                            width: Theme.s(108); height: width
                            radius: Theme.radiusControl
                            color: Theme.layer3
                            Icon { anchors.centerIn: parent; text: "music_note"; color: Theme.textDim; size: Theme.s(32) }
                            Image { anchors.fill: parent; source: card.p.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: Theme.s(216) }
                        }

                        Column {
                            anchors { left: art.right; leftMargin: Theme.s(14); right: parent.right; rightMargin: Theme.s(14); top: art.top }
                            spacing: Theme.s(2)
                            Label { width: parent.width; text: card.p.trackTitle || "Unknown"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.Medium }
                            Label { width: parent.width; text: [card.p.trackArtist, card.p.identity].filter(Boolean).join(" · "); color: Theme.textDim; font.pixelSize: Theme.s(12) }
                            LiveBadge { visible: Media.isLive(card.p); small: true }
                        }

                        // Progreso (clic para saltar)
                        Item {
                            id: progress
                            anchors { left: art.right; leftMargin: Theme.s(14); right: parent.right; rightMargin: Theme.s(14) }
                            y: art.y + art.height - Theme.s(64)
                            height: Theme.s(20)
                            visible: card.p.lengthSupported && card.p.length > 0 && !Media.isLive(card.p)
                            Timer { running: win.open && card.p.isPlaying; interval: 1000; repeat: true; onTriggered: card.p.positionChanged() }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width; height: Theme.s(4); radius: height / 2
                                color: Theme.layer4
                                Rectangle {
                                    width: parent.width * Math.min(1, card.p.position / card.p.length)
                                    height: parent.height; radius: parent.radius
                                    color: Theme.primary
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                enabled: card.p.canSeek
                                cursorShape: Qt.PointingHandCursor
                                onClicked: m => card.p.position = card.p.length * m.x / width
                            }
                        }
                        Label {
                            anchors { left: progress.left; top: progress.bottom }
                            visible: progress.visible
                            text: win.fmt(card.p.length > 0 ? Math.min(card.p.position, card.p.length) : card.p.position); color: Theme.textDim; font.pixelSize: Theme.s(11)
                        }
                        Label {
                            anchors { right: progress.right; top: progress.bottom }
                            visible: progress.visible
                            text: win.fmt(card.p.length); color: Theme.textDim; font.pixelSize: Theme.s(11)
                        }

                        Row {
                            anchors { horizontalCenter: progress.horizontalCenter; bottom: art.bottom }
                            spacing: Theme.s(6)
                            BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); enabled: card.p.canGoPrevious; onClicked: card.p.previous()
                                Icon { text: "skip_previous"; fill: true; size: Theme.s(22) } }
                            BarButton {
                                implicitWidth: Theme.s(48); implicitHeight: Theme.s(36)
                                baseColor: Theme.primary
                                onClicked: card.p.togglePlaying()
                                Icon { text: card.p.isPlaying ? "pause" : "play_arrow"; fill: true; size: Theme.s(22); color: Theme.textOnPrimary }
                            }
                            BarButton { implicitWidth: Theme.s(36); implicitHeight: Theme.s(36); enabled: card.p.canGoNext; onClicked: card.p.next()
                                Icon { text: "skip_next"; fill: true; size: Theme.s(22) } }
                        }
                    }
                }
            }
        }
    }
}
