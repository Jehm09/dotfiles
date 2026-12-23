pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Fondo de pantalla (de la carpeta del fondo actual, o la que se elija), el reloj y las imágenes/GIF del escritorio.
Page {
    id: page
    title: "Background"
    description: "Pick a wallpaper; the colors of everything follow it."
    readonly property var clock: Config.options.background.clock
    // Monitor al que se aplica el fondo elegido ("" = todos); Inicio lo fija al tocar un monitor.
    // Los monitores de izquierda a derecha.
    readonly property string target: GlobalState.wallpaperTarget
    readonly property var screens: [...Quickshell.screens].sort((a, b) => a.x - b.x)
    function screenLabel(s) { return s.model || s.name; }
    // Distintos por monitor: cada fondo marcado dice en cuál está
    readonly property bool split: IiConfig.wallpapers.length > 1

    Section {
        icon: "wallpaper"; title: "Wallpaper"; subtitle: Wallpapers.directory
        SettingRow {
            divider: false
            label: "Default folder"
            description: "Where wallpapers are picked from. Empty = the folder of the current wallpaper"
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
                        onEditingFinished: Config.options.background.wallpaperDir = text.trim().replace(/^~/, Paths.home).replace(/\/$/, "")
                    }
                    // Vacío: muestra la carpeta que se está usando
                    Label {
                        anchors { fill: dirInput }
                        visible: dirInput.text === "" && !dirInput.activeFocus
                        verticalAlignment: Text.AlignVCenter; elide: Text.ElideMiddle
                        text: Wallpapers.directory.replace(Paths.home, "~") + "  (automatic)"
                        color: Theme.textDim; font.pixelSize: Theme.s(12)
                    }
                }
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(10); baseColor: Theme.layer2; tooltip: "Choose the folder"
                    enabled: !dirPicker.running; onClicked: dirPicker.running = true
                    Icon { text: "folder_open"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Choose…"; anchors.verticalCenter: parent.verticalCenter } }
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(7); baseColor: Theme.layer2; tooltip: "Back to automatic"
                    visible: Config.options.background.wallpaperDir !== ""
                    onClicked: Config.options.background.wallpaperDir = ""
                    Icon { text: "close"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter } }
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(10); baseColor: Theme.layer2
                    Icon { text: "shuffle"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Random"; anchors.verticalCenter: parent.verticalCenter }
                    onClicked: Wallpapers.random(page.target) }
            }
            Process {
                id: dirPicker
                command: ["zenity", "--file-selection", "--directory", "--title=Wallpaper folder", "--filename=" + Wallpapers.directory + "/"]
                stdout: StdioCollector {
                    onStreamFinished: { const dir = text.trim(); if (dir.startsWith("/")) Config.options.background.wallpaperDir = dir.replace(/\/$/, ""); }
                }
            }
        }
        SettingRow {
            visible: page.screens.length > 1
            label: "Apply to"; description: "Each monitor can have its own wallpaper"
            Segmented {
                options: [{ value: "", label: page.screens.length === 2 ? "Both" : "All" }]
                    .concat(page.screens.map(s => ({ value: s.name, label: page.screenLabel(s) })))
                value: page.target
                onPicked: v => GlobalState.wallpaperTarget = v
            }
        }
        SettingRow {
            label: "Built-in"; description: "Space scenes in the theme colors"
            Row {
                spacing: Theme.s(8)
                Repeater {
                    model: Wallpapers.builtins
                    Item {
                        id: builtin
                        required property var modelData
                        readonly property bool current: page.screens.some(s => (!page.target || s.name === page.target)
                            && IiConfig.wallpaperFor(s.name) === Wallpapers.builtinPng(modelData.name))
                        width: Theme.s(112); height: Theme.s(63)
                        ClippingRectangle {
                            anchors.fill: parent
                            radius: Theme.radiusControl
                            color: Theme.layer2
                            border.width: builtin.current ? Theme.s(3) : 0
                            border.color: Theme.primary
                            Image { anchors.fill: parent; source: "file://" + Wallpapers.builtinThumb(builtin.modelData.name)
                                fillMode: Image.PreserveAspectCrop; asynchronous: true }
                            Rectangle { anchors.fill: parent; color: "white"; opacity: bma.pressed ? 0.15 : bma.containsMouse ? 0.08 : 0 }
                        }
                        MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: Wallpapers.useBuiltin(builtin.modelData.name, page.target) }
                        ToolTipLabel { text: builtin.modelData.label; shown: bma.containsMouse }
                    }
                }
            }
        }
        WallpaperThumbs { id: thumbCache; dir: Wallpapers.directory }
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
                // En qué monitores está este fondo (con uno elegido, solo ese cuenta)
                readonly property var owners: page.screens.filter(s => (!page.target || s.name === page.target) && IiConfig.wallpaperFor(s.name) === filePath)
                readonly property bool current: owners.length > 0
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
                        // Miniatura del caché (los originales pesan 10+ MB y dejaban la grilla vacía)
                        source: thumbCache.source(cell.filePath)
                        sourceSize.width: thumbCache.fallback(cell.filePath) ? grid.cellWidth : 0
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
                        width: badge.implicitWidth + (badgeName.visible ? Theme.s(14) : Theme.s(4)); height: Theme.s(22); radius: height / 2
                        color: Theme.primary
                        Row {
                            id: badge
                            anchors.centerIn: parent
                            spacing: Theme.s(4)
                            Icon { text: "check"; size: Theme.s(15); color: Theme.textOnPrimary; anchors.verticalCenter: parent.verticalCenter }
                            Label {
                                id: badgeName
                                visible: page.split && !page.target
                                text: cell.owners.map(s => page.screenLabel(s)).join(" · ")
                                color: Theme.textOnPrimary; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Wallpapers.set(cell.filePath, page.target) }
            }
            Label { anchors.centerIn: parent; visible: grid.count === 0; text: "No images in this folder"; color: Theme.textDim }
        }
    }

    Section {
        icon: "schedule"; title: "Desktop clock"
        SettingRow { divider: false; label: "Show"
            Switch { checked: page.clock.enable; onToggled: page.clock.enable = !page.clock.enable } }
        SettingRow { label: "Style"
            Segmented { options: [{ value: "cookie", label: "Clock", icon: "schedule" }, { value: "digital", label: "Digital", icon: "timer_10" },
                    { value: "stacked", label: "Stacked", icon: "view_agenda" }, { value: "glass", label: "Glass", icon: "web_asset" },
                    { value: "words", label: "Words", icon: "text_fields" }]
                value: page.clock.style; onPicked: v => page.clock.style = v } }
        SettingRow { label: "Size"
            ValueSlider { value: page.clock.size; from: 0.5; to: 2; stepSize: 0.05; suffix: "%"; displayFactor: 100; onMoved: v => page.clock.size = v } }
        SettingRow { label: "Date"
            Switch { checked: page.clock.showDate; onToggled: page.clock.showDate = !page.clock.showDate } }
        SettingRow { label: "Weather"
            Switch { checked: page.clock.showWeather; onToggled: page.clock.showWeather = !page.clock.showWeather } }
        SettingRow { label: "Next event"; description: "From your calendar, today or tomorrow"; visible: page.clock.style === "glass"
            Switch { checked: page.clock.showEvent; onToggled: page.clock.showEvent = !page.clock.showEvent } }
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

    // --- Imágenes del escritorio (modules/background/DesktopImages.qml) ---
    readonly property var bg: Config.options.background
    function updateImage(id, changes) { bg.images = bg.images.map(i => i.id === id ? Object.assign({}, i, changes) : i); }
    function addImage(path) { bg.images = [...bg.images, { id: Date.now().toString(36), path, screen: "", positions: {}, scale: 1, opacity: 1 }]; }
    Process {
        id: desktopImagePicker
        command: ["zenity", "--file-selection", "--title=Desktop image", "--file-filter=Images and GIFs | *.gif *.png *.jpg *.jpeg *.webp *.svg"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path.startsWith("/")) { page.addImage(path); page.bg.showImages = true; }
            }
        }
    }

    Section {
        icon: "imagesmode"; title: "Desktop images"
        actions: [
            BarButton {
                implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                enabled: !desktopImagePicker.running
                onClicked: desktopImagePicker.running = true
                Icon { text: "add_photo_alternate"; size: Theme.s(16); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                Label { text: "Add image or GIF"; anchors.verticalCenter: parent.verticalCenter }
            }
        ]
        SettingRow { divider: false; label: "Show"; description: "With nothing added, turning it on adds the default animated image"
            Switch { checked: page.bg.showImages
                onToggled: { page.bg.showImages = !page.bg.showImages; if (page.bg.showImages && page.bg.images.length === 0) page.addImage(Paths.defaultGif); } } }
        Label {
            visible: page.bg.images.length === 0
            width: parent.width; topPadding: Theme.s(12); bottomPadding: Theme.s(12)
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            text: "Nothing yet. Added images stay on the desktop: drag them to place them and use the mouse wheel over them to resize."
            color: Theme.textDim
        }
        Repeater {
            // Por id: mover un slider no recrea la fila mientras se arrastra
            model: ScriptModel { values: page.bg.images.map(i => i.id) }
            Column {
                id: imgRow
                required property string modelData
                required property int index
                readonly property var entry: page.bg.images.find(i => i.id === modelData) ?? ({})
                FileCheck { id: imgFile; path: (imgRow.entry.path ?? "").startsWith("/") ? imgRow.entry.path : "" }
                readonly property bool missing: imgFile.checked && !imgFile.exists
                width: parent.width
                Rectangle { visible: imgRow.index > 0; width: parent.width; height: 1; color: Theme.line }
                Item {
                    width: parent.width; height: Theme.s(60)
                    Rectangle {
                        id: thumb
                        width: Theme.s(44); height: width; radius: Theme.s(8); color: Theme.layer2; clip: true
                        anchors.verticalCenter: parent.verticalCenter
                        AnimatedImage { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false; playing: false   // miniatura: el primer cuadro
                            source: imgFile.exists ? "file://" + imgRow.entry.path : "" }
                        Icon { anchors.centerIn: parent; visible: imgRow.missing; text: "broken_image"; size: Theme.s(20); color: Theme.error }
                    }
                    Column {
                        anchors { left: thumb.right; leftMargin: Theme.s(12); right: imgButtons.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                        Label { width: parent.width; text: (imgRow.entry.path ?? "").split("/").pop(); color: Theme.textHi }
                        Label { width: parent.width; text: imgRow.missing ? "File not found: " + imgRow.entry.path : imgRow.entry.path ?? ""
                            color: imgRow.missing ? Theme.error : Theme.textDim; font.pixelSize: Theme.s(11.5); elide: Text.ElideMiddle }
                    }
                    Row {
                        id: imgButtons
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(6)
                        BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2; tooltip: "Back to the center of the screen"
                            onClicked: page.updateImage(imgRow.modelData, { positions: {} }); Label { text: "Reset position" } }
                        BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); baseColor: Theme.layer2; tooltip: "Remove"
                            onClicked: page.bg.images = page.bg.images.filter(i => i.id !== imgRow.modelData)
                            Icon { text: "delete"; size: Theme.s(17); color: Theme.error } }
                    }
                }
                SettingRow { divider: false; label: "Monitor"
                    Segmented {
                        options: [{ value: "", label: "Main" }, { value: "all", label: "All" }, ...Quickshell.screens.map(s => ({ value: s.name, label: s.name }))]
                        value: imgRow.entry.screen ?? ""; onPicked: v => page.updateImage(imgRow.modelData, { screen: v })
                    }
                }
                SettingRow { divider: false; label: "Size"; description: "Or the mouse wheel over it"
                    ValueSlider { value: imgRow.entry.scale ?? 1; from: 0.1; to: 3; stepSize: 0.05; suffix: "%"; displayFactor: 100
                        onMoved: v => page.updateImage(imgRow.modelData, { scale: v }) } }
                SettingRow { divider: false; label: "Opacity"
                    ValueSlider { value: imgRow.entry.opacity ?? 1; from: 0.1; to: 1; stepSize: 0.05; suffix: "%"; displayFactor: 100
                        onMoved: v => page.updateImage(imgRow.modelData, { opacity: v }) } }
            }
        }
        SettingRow { visible: page.bg.images.length > 0; label: "Pause behind windows"; description: "GIFs stop while the workspace has windows (saves CPU)"
            Switch { checked: page.bg.pauseImagesBehindWindows; onToggled: page.bg.pauseImagesBehindWindows = !page.bg.pauseImagesBehindWindows } }
    }
}
