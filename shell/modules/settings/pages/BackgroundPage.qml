pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Fondo de pantalla (de la carpeta del fondo actual, o la que se elija) y el reloj del escritorio.
Page {
    id: page
    title: "Background"
    description: "Pick a wallpaper; the colors of everything follow it."
    readonly property var clock: Config.options.background.clock

    Section {
        icon: "wallpaper"; title: "Wallpaper"; subtitle: Wallpapers.directory
        SettingRow {
            divider: false
            label: "Folder"
            description: "Empty = the folder of the current wallpaper"
            Row {
                spacing: Theme.s(6)
                Rectangle {
                    width: Theme.s(260); height: Theme.s(30); radius: Theme.radiusControl
                    color: Theme.layer2; border.width: 1; border.color: dirInput.activeFocus ? Theme.primary : Theme.line
                    TextInput {
                        id: dirInput
                        anchors { fill: parent; leftMargin: Theme.s(8); rightMargin: Theme.s(8) }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.s(12); clip: true
                        text: Config.options.background.wallpaperDir
                        onEditingFinished: Config.options.background.wallpaperDir = text.replace(/^~/, Paths.home).replace(/\/$/, "")
                    }
                }
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(10); baseColor: Theme.layer2
                    Icon { text: "shuffle"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Random"; anchors.verticalCenter: parent.verticalCenter }
                    onClicked: Wallpapers.random() }
            }
        }
        GridView {
            id: grid
            width: parent.width
            readonly property int cols: Math.max(3, Math.floor(width / Theme.s(190)))
            cellWidth: width / cols
            cellHeight: cellWidth * 0.62
            height: Math.min(Theme.s(520), Math.ceil(count / cols) * cellHeight)
            clip: true
            model: Wallpapers.model
            delegate: Item {
                id: cell
                required property string filePath
                required property string fileName
                readonly property bool current: filePath === Wallpapers.current
                readonly property bool video: /\.(mp4|webm|mkv)$/i.test(fileName)
                width: grid.cellWidth; height: grid.cellHeight
                ClippingRectangle {
                    anchors { fill: parent; margins: Theme.s(4) }
                    radius: Theme.radiusControl
                    color: Theme.layer2
                    border.width: cell.current ? Theme.s(3) : 0
                    border.color: Theme.primary
                    Image {
                        anchors.fill: parent
                        visible: !cell.video
                        source: cell.video ? "" : "file://" + cell.filePath
                        sourceSize.width: grid.cellWidth
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }
                    Icon { anchors.centerIn: parent; visible: cell.video; text: "movie"; color: Theme.textDim; size: Theme.s(28) }
                    Rectangle {
                        anchors.fill: parent
                        color: "white"
                        opacity: ma.pressed ? 0.15 : ma.containsMouse ? 0.08 : 0
                    }
                    Rectangle {
                        visible: cell.current
                        anchors { right: parent.right; top: parent.top; margins: Theme.s(8) }
                        width: Theme.s(22); height: width; radius: width / 2; color: Theme.primary
                        Icon { anchors.centerIn: parent; text: "check"; size: Theme.s(15); color: Theme.onPrimary }
                    }
                }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Wallpapers.set(cell.filePath) }
            }
            Label { anchors.centerIn: parent; visible: grid.count === 0; text: "No images in this folder"; color: Theme.textDim }
        }
    }

    Section {
        icon: "schedule"; title: "Desktop clock"
        SettingRow { divider: false; label: "Show"
            Switch { checked: page.clock.enable; onToggled: page.clock.enable = !page.clock.enable } }
        SettingRow { label: "Style"
            Segmented { options: [{ value: "cookie", label: "Clock", icon: "schedule" }, { value: "digital", label: "Digital", icon: "timer_10" }]
                value: page.clock.style; onPicked: v => page.clock.style = v } }
        SettingRow { label: "Seconds hand"; visible: page.clock.style === "cookie"
            Switch { checked: page.clock.showSeconds; onToggled: page.clock.showSeconds = !page.clock.showSeconds } }
        SettingRow { label: "Waves"; description: "Number of bumps around the clock"; visible: page.clock.style === "cookie"
            ValueSlider { value: page.clock.sides; from: 0; to: 16; stepSize: 1; onMoved: v => page.clock.sides = v } }
        SettingRow { label: "Monitor"; description: "Main = the first one in Display → Order. On each monitor it keeps its own position."
            Segmented {
                options: [{ value: "", label: "Main" }, { value: "all", label: "All" }, ...Quickshell.screens.map(s => ({ value: s.name, label: s.name }))]
                value: page.clock.screen; onPicked: v => page.clock.screen = v
            }
        }
        SettingRow { label: "Position"; description: "Drag the clock on the desktop to move it"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Reset" } onClicked: { page.clock.positions = {}; page.clock.x = -1; page.clock.y = -1; } }
        }
    }
}
