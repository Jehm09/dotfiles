pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services

// Top of the home page: a card with the screens, each with its wallpaper, and on the right
// the colors with the strip they come from.
Rectangle {
    id: root
    signal openPage(string key)
    readonly property real cardPad: Theme.s(14)
    radius: Theme.radiusCard
    color: Theme.layer2
    border.width: 1; border.color: Theme.line
    implicitHeight: Math.max(Theme.s(178), head.height + Theme.s(10) + monRow.height, colors.implicitHeight) + cardPad * 2

    // Numbered like Display → Order (Screens.ordered) but placed as they sit on the desktop (Arrange)
    readonly property var mons: [...Screens.ordered].sort((a, b) => a.x - b.x || a.y - b.y)
    readonly property bool themed: (IiConfig.palette?.source ?? "") === "theme"
    readonly property var activeTheme: IiConfig.themes.find(t => t.id === (Toggles.darkMode ? IiConfig.palette?.theme?.dark : IiConfig.palette?.theme?.light)) ?? null
    readonly property var schemeNames: ({ "scheme-neutral": "neutral", "scheme-tonal-spot": "tonal spot", "scheme-vibrant": "vibrant",
        "scheme-expressive": "expressive", "scheme-monochrome": "monochrome" })
    function wallpaperFor(output) { GlobalState.wallpaperTarget = output; root.openPage("background"); }

    // ---------- Pantallas ----------
    Item {
        id: screens
        x: root.cardPad + Theme.s(2); y: root.cardPad
        width: colors.x - x - Theme.s(36)   // same breathing room on each side of the divider (it's at colors.x - 18)
        height: parent.height - root.cardPad * 2

        Item {
            id: head
            width: parent.width; height: Theme.s(30)
            Label { anchors.verticalCenter: parent.verticalCenter; text: "SCREENS"; color: Theme.textDim; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8) }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(6)
                BarButton {
                    implicitHeight: Theme.s(30); padding: Theme.s(12); spacing: Theme.s(6)
                    baseColor: Theme.layer3; border.width: 1; border.color: Theme.line
                    Icon { text: "tune"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Arrange"; anchors.verticalCenter: parent.verticalCenter }
                    onClicked: root.openPage("display")
                }
                BarButton {
                    implicitHeight: Theme.s(30); padding: Theme.s(12); spacing: Theme.s(6)
                    baseColor: Theme.primary
                    Icon { text: "wallpaper"; size: Theme.s(16); color: Theme.textOnPrimary; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Change"; color: Theme.textOnPrimary; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    onClicked: root.wallpaperFor("")
                }
            }
        }

        // Numbered screens with their wallpaper, their stand and, below, name and resolution
        Row {
            id: monRow
            readonly property real tileW: Math.min(Theme.s(210), (screens.width - spacing * Math.max(0, root.mons.length - 1)) / Math.max(1, root.mons.length))
            anchors.horizontalCenter: parent.horizontalCenter
            y: head.height + (screens.height - head.height - height) / 2
            spacing: Theme.s(18)
            Repeater {
                model: root.mons
                delegate: Item {
                    id: mon
                    required property var modelData
                    required property int index
                    readonly property bool main: modelData.name === Screens.mainName
                    width: monRow.tileW; height: monScreen.height + Theme.s(10) + info.height
                    Rectangle {
                        id: monScreen
                        width: parent.width; height: width * 118 / 210
                        y: monArea.containsMouse ? -Theme.s(2) : 0
                        Behavior on y { Anim { duration: Theme.ms(200) } }
                        radius: Theme.s(6)
                        color: Theme.layer3
                        border.width: Theme.s(2); border.color: mon.main ? Theme.primary : Theme.outlineDim
                        ClippingRectangle {
                            anchors { fill: parent; margins: parent.border.width }
                            radius: parent.radius - parent.border.width
                            color: "transparent"
                            WallpaperPreview { anchors.fill: parent; output: mon.modelData.name; sourceWidth: Theme.s(420) }
                            Rectangle { anchors.fill: parent; color: Theme.bg; opacity: monArea.containsMouse ? 0.15 : 0.35
                                Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } } }
                        }
                        Label { anchors.centerIn: parent; text: Screens.numberOf(mon.modelData.name); font.pixelSize: Theme.s(26); font.weight: Font.DemiBold
                            color: mon.main ? Theme.primary : Theme.textHi; style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.35) }
                        // Monitor stand
                        Rectangle { anchors { top: parent.bottom; topMargin: Theme.s(2); horizontalCenter: parent.horizontalCenter }
                            width: Theme.s(30); height: Theme.s(5); radius: Theme.s(2); color: Theme.outlineDim }
                    }
                    Column {
                        id: info
                        anchors { top: monScreen.bottom; topMargin: Theme.s(12); horizontalCenter: parent.horizontalCenter }
                        spacing: Theme.s(2)
                        Label { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, mon.width + monRow.spacing); horizontalAlignment: Text.AlignHCenter
                            color: Theme.textDim; font.pixelSize: Theme.s(11)
                            text: (mon.modelData.model || mon.modelData.name) + (mon.main ? " · main" : "") }
                        // On two lines: on one it didn't fit and got cut
                        Label { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textDim; font.pixelSize: Theme.s(11)
                            text: `${mon.modelData.width}×${mon.modelData.height} · ${Math.round(mon.modelData.refreshRate)} Hz` }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Change this wallpaper"; color: Theme.primary; font.pixelSize: Theme.s(11)
                            opacity: monArea.containsMouse ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } } }
                    }
                    // Click: this monitor's wallpaper (Background with "Apply to" set to it)
                    MouseArea { id: monArea; anchors.fill: monScreen; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: root.wallpaperFor(mon.modelData.name) }
                }
            }
        }
    }

    // ---------- Colors ----------
    Rectangle { x: colors.x - Theme.s(18); y: root.cardPad; width: 1; height: parent.height - root.cardPad * 2; color: Theme.line }
    Column {
        id: colors
        x: parent.width - width - root.cardPad - Theme.s(2)
        width: Theme.s(300)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.s(6)
        Label { text: "COLORS"; color: Theme.textDim; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8) }
        // The strip the colors come from (a slice of each wallpaper, like the one matugen uses)
        ClippingRectangle {
            width: parent.width; height: Theme.s(44)
            radius: Theme.radiusControl
            color: Theme.layer3
            border.width: 1; border.color: Theme.outlineDim
            WallpaperPreview { anchors.fill: parent; sourceWidth: Theme.s(600) }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.wallpaperFor("") }
        }
        Label {
            width: parent.width; topPadding: Theme.s(4)
            text: root.themed ? (root.activeTheme?.name ?? "Fixed theme") : IiConfig.wallpapers.length > 1 ? "From both wallpapers" : "From the wallpaper"
            color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold
        }
        Label {
            width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(12)
            text: [root.themed ? "Fixed theme" : "Matugen", root.themed ? "" : root.schemeNames[IiConfig.palette?.type] ?? "auto",
                Toggles.darkMode ? "dark" : "light"].filter(s => s).join(" · ")
        }
        Row {
            topPadding: Theme.s(4); bottomPadding: Theme.s(6)
            spacing: Theme.s(5)
            Repeater {
                model: [Theme.primary, Theme.secondary, Theme.tertiary, Theme.primaryContainer, Theme.bg]
                Rectangle { required property color modelData; width: Theme.s(18); height: width; radius: Theme.s(5); color: modelData
                    border.width: 1; border.color: Theme.outlineDim }
            }
        }
        BarButton {
            implicitHeight: Theme.s(30); padding: Theme.s(12); spacing: Theme.s(6)
            baseColor: Theme.layer3; border.width: 1; border.color: Theme.line
            Icon { text: "palette"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
            Label { text: "Colors"; anchors.verticalCenter: parent.verticalCenter }
            onClicked: root.openPage("themes")
        }
    }
}
