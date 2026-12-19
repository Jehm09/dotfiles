pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services

// Arriba del inicio (mockup 08): tarjeta del fondo con sus colores y tarjeta de los monitores.
Item {
    id: root
    signal openPage(string key)
    readonly property real cardPad: Theme.s(14)

    // ---------- Wallpaper & colors ----------
    Rectangle {
        id: wallCard
        width: (parent.width - Theme.s(14)) * 1.25 / 2.25; height: parent.height
        radius: Theme.radiusCard
        color: Theme.layer2
        border.width: 1; border.color: Theme.line

        readonly property bool themed: (IiConfig.palette?.source ?? "") === "theme"
        readonly property string fileName: IiConfig.wallpaperPath.split("/").pop().replace(/\.[^.]+$/, "")
        // "midnight_hills-4k" → "Midnight hills 4k"
        readonly property string prettyName: {
            const s = fileName.replace(/[-_.]+/g, " ").trim();
            return s ? s[0].toUpperCase() + s.slice(1) : "No wallpaper";
        }

        ClippingRectangle {
            id: thumb
            x: root.cardPad; anchors.verticalCenter: parent.verticalCenter
            height: Math.min(parent.height - root.cardPad * 2, Theme.s(135))
            width: Math.min(height * 16 / 9, parent.width * 0.45)
            radius: Theme.radiusControl
            color: Theme.layer3
            border.width: 1; border.color: Theme.outlineDim
            Image {
                anchors.fill: parent
                source: IiConfig.wallpaperThumb
                sourceSize.width: Theme.s(480)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            // La barra arriba, como en la pantalla real
            Rectangle { width: parent.width; height: Theme.s(6); color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.8) }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openPage("background") }
        }
        Column {
            anchors { left: thumb.right; leftMargin: Theme.s(16); right: parent.right; rightMargin: root.cardPad; verticalCenter: parent.verticalCenter }
            spacing: Theme.s(6)
            Label { text: "WALLPAPER & COLORS"; color: Theme.textDim; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8) }
            Label { width: parent.width; text: wallCard.prettyName; color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.DemiBold }
            Label { width: parent.width; color: Theme.textDim; font.pixelSize: Theme.s(12)
                text: wallCard.themed ? "Colors from a fixed theme" : "Colors generated from this wallpaper" }
            Row {
                topPadding: Theme.s(4); bottomPadding: Theme.s(6)
                spacing: Theme.s(5)
                Repeater {
                    model: [Theme.primary, Theme.secondary, Theme.tertiary, Theme.primaryContainer, Theme.bg]
                    Rectangle { required property color modelData; width: Theme.s(18); height: width; radius: Theme.s(5); color: modelData
                        border.width: 1; border.color: Theme.outlineDim }
                }
            }
            Row {
                spacing: Theme.s(6)
                BarButton {
                    implicitHeight: Theme.s(30); padding: Theme.s(12); spacing: Theme.s(6)
                    baseColor: Theme.primary
                    Icon { text: "wallpaper"; size: Theme.s(16); color: Theme.onPrimary; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Change"; color: Theme.onPrimary; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                    onClicked: root.openPage("background")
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
    }

    // ---------- Displays ----------
    Rectangle {
        id: displays
        anchors { left: wallCard.right; leftMargin: Theme.s(14); right: parent.right; top: parent.top; bottom: parent.bottom }
        radius: Theme.radiusCard
        color: Theme.layer2
        border.width: 1; border.color: Theme.line

        // En el orden de Display → Orden (el 1 es el principal), con lo que reporta Hyprland de cada uno
        readonly property var mons: {
            const all = Hyprland.monitors.values.map(m => m.lastIpcObject).filter(m => m && m.width);
            const order = IiConfig.displayOrder ?? [];
            const rank = m => { const i = order.indexOf(m.description); return i < 0 ? order.length + m.x / 1e5 : i; };
            return all.sort((a, b) => rank(a) - rank(b));
        }

        Item {
            id: head
            x: root.cardPad; y: root.cardPad
            width: parent.width - root.cardPad * 2; height: Theme.s(30)
            Label { anchors.verticalCenter: parent.verticalCenter; text: "DISPLAYS"; color: Theme.textDim; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8) }
            BarButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                implicitHeight: Theme.s(30); padding: Theme.s(12); spacing: Theme.s(6)
                baseColor: Theme.layer3; border.width: 1; border.color: Theme.line
                Icon { text: "tune"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                Label { text: "Arrange"; anchors.verticalCenter: parent.verticalCenter }
                onClicked: root.openPage("display")
            }
        }

        // Pantallas numeradas con su pie y, debajo, nombre y resolución
        Row {
            id: monRow
            readonly property real labelH: Theme.s(40)
            readonly property real tileW: Math.min(Theme.s(150), (displays.width - root.cardPad * 2 - spacing * Math.max(0, displays.mons.length - 1)) / Math.max(1, displays.mons.length))
            anchors.horizontalCenter: parent.horizontalCenter
            y: head.y + head.height + (displays.height - head.y - head.height - root.cardPad - height) / 2
            spacing: Theme.s(10)
            Repeater {
                model: displays.mons
                delegate: Item {
                    id: mon
                    required property var modelData
                    required property int index
                    readonly property bool main: modelData.name === Screens.mainName
                    width: monRow.tileW; height: monScreen.height + Theme.s(12) + monRow.labelH
                    Rectangle {
                        id: monScreen
                        width: parent.width; height: width * 88 / 150
                        y: monArea.containsMouse ? -Theme.s(2) : 0
                        Behavior on y { Anim { duration: 200 } }
                        radius: Theme.s(6)
                        color: mon.main ? Theme.primaryContainer : Theme.layer3
                        border.width: Theme.s(2); border.color: mon.main ? Theme.primary : Theme.outlineDim
                        Label { anchors.centerIn: parent; text: mon.index + 1; font.pixelSize: Theme.s(26); font.weight: Font.DemiBold
                            color: mon.main ? Theme.primary : Theme.textDim }
                        // Pie del monitor
                        Rectangle { anchors { top: parent.bottom; topMargin: Theme.s(2); horizontalCenter: parent.horizontalCenter }
                            width: Theme.s(30); height: Theme.s(5); radius: Theme.s(2); color: Theme.outlineDim }
                    }
                    Column {
                        anchors { top: monScreen.bottom; topMargin: Theme.s(14); horizontalCenter: parent.horizontalCenter }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, mon.width + Theme.s(20)); horizontalAlignment: Text.AlignHCenter
                            text: (mon.modelData.model || mon.modelData.name) + (mon.main ? " · main" : ""); color: Theme.textDim; font.pixelSize: Theme.s(11) }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textDim; font.pixelSize: Theme.s(11)
                            text: `${mon.modelData.width}×${mon.modelData.height} · ${Math.round(mon.modelData.refreshRate)} Hz` }
                    }
                    MouseArea { id: monArea; anchors.fill: monScreen; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.openPage("display") }
                }
            }
        }
    }
}
