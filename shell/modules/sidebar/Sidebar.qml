import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.media

// Right sidebar (Super+N, or a click on the bar's states/notifications): islands floating over the desktop, and
// only the ones with something to show. They slide in from the edge; a click outside or Esc closes them.
Scope {
    FocusedScreen { id: fs; shown: GlobalState.sidebarOpen }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            readonly property bool open: GlobalState.sidebarOpen && firstFrame.done
            FirstFrame { id: firstFrame }
            screen: fs.screen
            anchors { top: true; right: true; bottom: true }
            implicitWidth: Theme.s(440)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "shell:sidebar"
            WlrLayershell.keyboardFocus: GlobalState.sidebarOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"
            // Below the bar
            margins.top: Theme.s(Config.options.bar.height)

            property string page: ""        // "" | "wifi" | "bluetooth" | "output" | "input"

            HyprlandFocusGrab {
                windows: [win, ...GlobalState.grabWindows]
                active: GlobalState.sidebarOpen
                onCleared: GlobalState.sidebarOpen = false
            }

            // The gaps between islands count as outside
            MouseArea { anchors.fill: parent; onClicked: GlobalState.sidebarOpen = false }

            Item {
                id: area
                anchors { fill: parent; margins: Theme.s(12) }
                focus: win.open
                Keys.onEscapePressed: { if (win.page) win.page = ""; else GlobalState.sidebarOpen = false; }

                // --- islands ---
                Flickable {
                    id: flick
                    // On a short screen with everything unfolded they scroll
                    anchors.fill: parent
                    contentHeight: islands.height
                    interactive: contentHeight > height + 1
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property bool shown: win.open && win.page === ""

                    MouseArea { width: flick.width; height: Math.max(flick.height, flick.contentHeight); onClicked: GlobalState.sidebarOpen = false }
                    Column {
                        id: islands
                        width: parent.width

                        Island {
                            id: controls
                            width: parent.width
                            entered: flick.shown
                            ControlsCard { width: parent.width; onOpenPage: p => win.page = p }
                        }
                        Island {
                            id: media
                            width: parent.width
                            entered: flick.shown; order: 1
                            present: !!Media.player
                            framed: false; padding: 0
                            // Style in Settings → Interface → Music player
                            PlayerCard {
                                width: parent.width
                                pad: Theme.s(14)
                                radius: media.radius
                                baseColor: Theme.layer1
                                style: Config.options.media.sidebarStyle
                                active: media.present && GlobalState.sidebarOpen
                            }
                        }
                        Island {
                            id: notifications
                            width: parent.width
                            entered: flick.shown; order: 2
                            present: Notifs.count > 0
                            animateHeight: false       // the list already moves row by row
                            NotificationList {
                                width: parent.width; height: implicitHeight
                                maxHeight: Math.max(Theme.s(150), flick.height - controls.height - media.height - date.height - notifications.padding * 2)
                            }
                        }
                        Island {
                            id: date
                            width: parent.width
                            entered: flick.shown; order: 3
                            DateCard { width: parent.width; height: implicitHeight }
                        }
                    }
                }

                // --- detail pages: one island in place of the others ---
                Island {
                    width: parent.width
                    entered: win.open && win.page !== ""
                    animateHeight: false
                    contentHeight: Math.min(area.height, Theme.s(640)) - padding * 2
                    Connections { target: win; function onPageChanged() { if (win.page) pageLoader.page = win.page; } }
                    Loader {
                        id: pageLoader
                        property string page: ""       // keeps the last one while it slides out
                        width: parent.width; height: parent.height
                        sourceComponent: ({ wifi: wifiPage, bluetooth: bluetoothPage, output: outputPage, input: inputPage })[page] ?? null
                    }
                }
                Component { id: wifiPage; WifiPage { onBack: win.page = "" } }
                Component { id: bluetoothPage; BluetoothPage { onBack: win.page = "" } }
                Component { id: outputPage; AudioPage { mixer: true; onBack: win.page = "" } }
                Component { id: inputPage; AudioPage { input: true; onBack: win.page = "" } }
            }
        }
    }
}
