pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// The bar: preview, modules per zone (dragged between zones and turned off without losing their spot),
// start button, each module's options and look. Applied instantly.
Page {
    id: page
    title: "Bar"
    description: "Modules, layout and the start button. Changes apply live."
    readonly property var bar: Config.options.bar

    readonly property var names: ({
        start: ["change_history", "Start button"], workspaces: ["more_horiz", "Workspaces"], app: ["title", "App name"],
        resources: ["monitoring", "Resources"], clock: ["schedule", "Clock · Weather"],
        tray: ["apps", "System tray"], updates: ["deployed_code", "Updates"], status: ["wifi", "Status"],
        notifications: ["notifications", "Notifications"]
    })
    readonly property var zones: ["left", "center", "right"]
    // Without modules that no longer exist (an old config can still have them)
    function known(list) { return list.filter(m => names[m]); }
    function shownIn(list) { return known(list).filter(m => !bar.hidden.includes(m)); }
    // Modules in no zone: listed as off at the end of the right one
    readonly property var unplaced: Object.keys(names).filter(k => !zones.some(z => bar[z].includes(k)))
    function modulesOf(zone) { return zone === "right" ? [...known(bar.right), ...unplaced] : known(bar[zone]); }
    function isOn(mod) { return !bar.hidden.includes(mod) && !unplaced.includes(mod); }
    function setOn(mod, on) {
        if (on && unplaced.includes(mod)) bar.right = [...bar.right, mod];
        bar.hidden = on ? bar.hidden.filter(m => m !== mod) : [...bar.hidden.filter(m => m !== mod), mod];
    }

    // --- Dragging modules between zones ---
    readonly property real rowH: Theme.s(38)
    readonly property real rowGap: Theme.s(4)
    readonly property real listTop: Theme.s(30)
    property string dragMod: ""
    property string dragZone: ""
    property int dropZone: -1
    property int dropIndex: -1
    property point dragPos

    function dragTo(p) {
        dragPos = p;
        const zw = zonesRow.width / 3;
        dropZone = Math.max(0, Math.min(2, Math.floor(p.x / zw)));
        const count = modulesOf(zones[dropZone]).length;
        dropIndex = Math.max(0, Math.min(count, Math.floor((p.y - listTop + rowH / 2) / (rowH + rowGap))));
    }
    function drop() {
        if (dragMod !== "" && dropZone >= 0) {
            const lists = { left: known(bar.left), center: known(bar.center), right: known(bar.right) };
            const from = lists[dragZone].indexOf(dragMod);
            let index = dropIndex;
            if (from >= 0) {
                lists[dragZone].splice(from, 1);
                if (zones[dropZone] === dragZone && index > from) index--;
            }
            const target = lists[zones[dropZone]];
            target.splice(Math.min(index, target.length), 0, dragMod);
            bar.left = lists.left; bar.center = lists.center; bar.right = lists.right;
        }
        dragMod = ""; dropZone = -1; dropIndex = -1;
    }

    Section {
        icon: "view_column"; title: "Layout"

        // Bar preview with the enabled modules
        Item { width: parent.width; height: Theme.s(14) }
        Rectangle {
            id: strip
            width: parent.width
            height: Theme.s(40)
            radius: Theme.radiusControl
            color: Theme.bg
            border.width: 1; border.color: Theme.line
            clip: true
            readonly property var shownLeft: page.shownIn(page.bar.left)
            readonly property var shownCenter: page.shownIn(page.bar.center)
            readonly property var shownRight: page.shownIn(page.bar.right)
            // If it doesn't fit with names (narrow window), the pills become icon only.
            // Measured with invisible copies with names so it doesn't depend on its own mode.
            readonly property bool compact: Math.max(fullL.width, fullR.width) + fullC.width / 2 + Theme.s(16) > width / 2
            Item {
                opacity: 0
                BarPreviewZone { id: fullL; names: page.names; modules: strip.shownLeft }
                BarPreviewZone { id: fullC; names: page.names; modules: strip.shownCenter }
                BarPreviewZone { id: fullR; names: page.names; modules: strip.shownRight }
            }
            BarPreviewZone { names: page.names; compact: strip.compact; highlight: page.dragMod; modules: strip.shownLeft; x: Theme.s(8) }
            BarPreviewZone { names: page.names; compact: strip.compact; highlight: page.dragMod; modules: strip.shownCenter; anchors.horizontalCenter: parent.horizontalCenter }
            BarPreviewZone { names: page.names; compact: strip.compact; highlight: page.dragMod; modules: strip.shownRight; anchors.right: parent.right; anchors.rightMargin: Theme.s(8) }
        }

        // Zones: drag from the handle to move; the switch turns the module off without removing it from its spot
        Item {
            id: zonesRow
            width: parent.width
            height: Math.max(...page.zones.map(z => page.modulesOf(z).length)) * (page.rowH + page.rowGap) + page.listTop + Theme.s(10) + Theme.s(24)

            Repeater {
                model: page.zones
                delegate: Rectangle {
                    id: zoneBox
                    required property string modelData
                    required property int index
                    readonly property var mods: page.modulesOf(modelData)
                    x: index * (zonesRow.width + Theme.s(10)) / 3
                    y: Theme.s(12)
                    width: (zonesRow.width - Theme.s(20)) / 3
                    height: zonesRow.height - Theme.s(24)
                    radius: Theme.radiusControl
                    color: Theme.layer2
                    border.width: 1
                    border.color: page.dropZone === index ? Theme.primary : "transparent"

                    Label { x: Theme.s(10); y: Theme.s(8); text: zoneBox.modelData.toUpperCase(); color: Theme.textDim; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: 0.8 }

                    Repeater {
                        model: zoneBox.mods
                        delegate: Rectangle {
                            id: modRow
                            required property string modelData
                            required property int index
                            readonly property bool on: page.isOn(modelData)
                            x: Theme.s(6); y: page.listTop + index * (page.rowH + page.rowGap)
                            width: zoneBox.width - Theme.s(12); height: page.rowH
                            radius: Theme.radiusSmall
                            color: Theme.layer3
                            opacity: page.dragMod === modelData ? 0.35 : 1

                            Icon {
                                id: grip
                                x: Theme.s(4); anchors.verticalCenter: parent.verticalCenter
                                text: "drag_indicator"; size: Theme.s(17); color: Theme.textDim
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -Theme.s(4)
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    preventStealing: true
                                    onPressed: m => { page.dragZone = zoneBox.modelData; page.dragMod = modRow.modelData; page.dragTo(mapToItem(zonesRow, m.x, m.y)); }
                                    onPositionChanged: m => page.dragTo(mapToItem(zonesRow, m.x, m.y))
                                    onReleased: page.drop()
                                    onCanceled: page.drop()
                                }
                            }
                            Icon { id: mi; anchors { left: grip.right; leftMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
                                text: page.names[modRow.modelData]?.[0] ?? "extension"; size: Theme.s(16); color: modRow.on ? Theme.primary : Theme.textDim }
                            Label { anchors { left: mi.right; leftMargin: Theme.s(8); right: sw.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                                text: page.names[modRow.modelData]?.[1] ?? modRow.modelData; font.pixelSize: Theme.s(12.5)
                                color: modRow.on ? Theme.text : Theme.textDim }
                            Switch {
                                id: sw
                                anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                                scale: 0.85
                                checked: modRow.on
                                onToggled: page.setOn(modRow.modelData, !modRow.on)
                            }
                        }
                    }
                    // Where the module will land
                    Rectangle {
                        visible: page.dropZone === zoneBox.index
                        x: Theme.s(6); width: zoneBox.width - Theme.s(12); height: Theme.s(2); radius: 1
                        y: page.listTop + page.dropIndex * (page.rowH + page.rowGap) - page.rowGap / 2 - 1
                        color: Theme.primary
                    }
                }
            }

            // What's being dragged follows the pointer
            Rectangle {
                visible: page.dragMod !== ""
                x: page.dragPos.x - Theme.s(16); y: page.dragPos.y - height / 2
                z: 10
                width: ghostRow.implicitWidth + Theme.s(20); height: page.rowH
                radius: Theme.radiusSmall
                color: Theme.layer4
                border.width: 1; border.color: Theme.primary
                Row {
                    id: ghostRow
                    anchors.centerIn: parent
                    spacing: Theme.s(8)
                    Icon { text: page.names[page.dragMod]?.[0] ?? ""; size: Theme.s(16); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: page.names[page.dragMod]?.[1] ?? ""; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
        SettingRow { icon: "align_horizontal_center"; label: "Center on"
            description: strip.shownCenter.includes(page.bar.centerAnchor)
                ? `${page.names[page.bar.centerAnchor]?.[1] ?? page.bar.centerAnchor} stays in the middle of the bar; the rest grow to its sides`
                : "The whole center group is centered"
            Segmented {
                options: [{ value: "group", label: "Whole group" }].concat(strip.shownCenter.map(m => ({ value: m, label: page.names[m]?.[1] ?? m })))
                value: strip.shownCenter.includes(page.bar.centerAnchor) ? page.bar.centerAnchor : "group"
                onPicked: v => page.bar.centerAnchor = v
            } }
    }

    Section {
        id: zoneSection
        icon: "right_panel_open"; title: "Controls & volume zone"
        HoverHandler { onHoveredChanged: GlobalState.previewSidebarArea = hovered }

        // The bar's three zones with their modules: click to add or remove one. While the mouse is
        // here they're also marked on the real bar.
        Item { width: parent.width; height: Theme.s(14) }
        Item {
            id: zonePick
            width: parent.width; height: Theme.s(58)
            readonly property real gap: Theme.s(6)
            readonly property real centerW: Math.max(Theme.s(90), mC.width + Theme.s(24))
            // Same as the bar: the center is centered and left/right reach it
            readonly property real centerX: (width - centerW) / 2
            readonly property real leftW: centerX - gap
            readonly property real rightX: centerX + centerW + gap
            function toggle(zone) {
                const list = Array.from(page.bar.sidebarZones);
                page.bar.sidebarZones = list.includes(zone) ? list.filter(z => z !== zone) : [...list, zone];
            }
            Item {
                opacity: 0
                BarPreviewZone { id: mC; compact: true; names: page.names; modules: page.shownIn(page.bar.center) }
            }
            Repeater {
                model: [
                    { key: "left", label: "Left", x: 0, w: zonePick.leftW, mods: page.bar.left },
                    { key: "center", label: "Center", x: zonePick.centerX, w: zonePick.centerW, mods: page.bar.center },
                    { key: "right", label: "Right", x: zonePick.rightX, w: zonePick.width - zonePick.rightX, mods: page.bar.right }
                ]
                delegate: Rectangle {
                    id: zoneBtn
                    required property var modelData
                    readonly property bool on: Array.from(page.bar.sidebarZones).includes(modelData.key)
                    x: modelData.x; width: modelData.w; height: zonePick.height
                    radius: Theme.radiusControl
                    color: on ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22) : zoneArea.containsMouse ? Theme.layer2 : Theme.bg
                    border.width: 1; border.color: on ? Theme.primary : Theme.line
                    Behavior on color { ColorAnim { duration: 150 } }
                    Row {
                        x: Theme.s(10); y: Theme.s(6)
                        spacing: Theme.s(4)
                        Icon { text: zoneBtn.on ? "check_circle" : "radio_button_unchecked"; size: Theme.s(13); fill: zoneBtn.on; color: zoneBtn.on ? Theme.primary : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: zoneBtn.modelData.label; font.pixelSize: Theme.s(10.5); color: zoneBtn.on ? Theme.textHi : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    }
                    BarPreviewZone {
                        id: zoneMods
                        compact: true; names: page.names
                        modules: page.shownIn(zoneBtn.modelData.mods)
                        // The modules where they sit on the bar: left, center or right
                        x: zoneBtn.modelData.key === "left" ? Theme.s(10) : zoneBtn.modelData.key === "right" ? zoneBtn.width - width - Theme.s(10) : (zoneBtn.width - width) / 2
                        anchors.verticalCenterOffset: Theme.s(8)
                        opacity: zoneBtn.on ? 1 : 0.6
                    }
                    MouseArea { id: zoneArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: zonePick.toggle(zoneBtn.modelData.key) }
                }
            }
        }
        SettingRow { divider: false; label: "What the zones do"
            description: "A click on a free spot opens the controls; the mouse wheel changes the volume, also with a panel open. Buttons keep their own click, and the wheel over the workspaces still switches workspaces." }
    }

    Section {
        icon: "change_history"; title: "Start button"
        SettingRow {
            divider: false
            label: "Icon"
            description: "Shown at the far left of the bar"
            Row {
                spacing: Theme.s(6)
                IconPick { selected: page.bar.startIcon === "arch"; onPicked: page.bar.startIcon = "arch"
                    Text { anchors.centerIn: parent; text: "\uf303"; font.family: Theme.fontMono; font.pixelSize: Theme.s(17); color: parent.parent.selected ? Theme.primary : Theme.textDim } }
                IconPick { selected: page.bar.startIcon === "spark"; onPicked: page.bar.startIcon = "spark"; glyph: "auto_awesome" }
                IconPick { selected: page.bar.startIcon === "dot"; onPicked: page.bar.startIcon = "dot"; glyph: "circle" }
                IconPick { selected: page.bar.startIcon === "grid"; onPicked: page.bar.startIcon = "grid"; glyph: "apps" }
                // Own image: chosen with the file picker
                IconPick {
                    selected: page.bar.startIcon.startsWith("/")
                    glyph: selected ? "" : "add_photo_alternate"
                    onPicked: imagePicker.running = true
                    Image {
                        visible: parent.parent.selected
                        anchors.centerIn: parent
                        width: Theme.s(20); height: Theme.s(20)
                        source: visible ? "file://" + page.bar.startIcon : ""
                        sourceSize: Qt.size(Theme.s(40), Theme.s(40))
                        fillMode: Image.PreserveAspectFit
                    }
                }
            }
        }
        SettingRow {
            label: "Left click"; description: "What the button opens; the launcher starts with your workspaces"
            Segmented { options: [{ value: "menu", label: "Window menu" }, { value: "launcher", label: "Launcher" }]
                value: page.bar.startLeft === "overview" ? "launcher" : page.bar.startLeft; onPicked: v => page.bar.startLeft = v }
        }
        SettingRow {
            label: "Right click"
            Dropdown {
                options: [{ value: "launcher", label: "Launcher", icon: "search" }, { value: "menu", label: "Window menu", icon: "select_window" },
                    { value: "sidebar", label: "Controls", icon: "right_panel_open" }, { value: "none", label: "Nothing", icon: "block" }]
                value: page.bar.startRight; onPicked: v => page.bar.startRight = v
            }
        }
    }

    Process {
        id: imagePicker
        command: ["zenity", "--file-selection", "--title=Start button icon", "--file-filter=Images | *.png *.svg *.jpg *.jpeg *.webp"]
        stdout: StdioCollector { onStreamFinished: { const path = text.trim(); if (path.startsWith("/")) page.bar.startIcon = path; } }
    }

    Section {
        icon: "tune"; title: "Module options"
        SettingRow { divider: false; icon: "more_horiz"; label: "Workspaces shown"; description: "App icons inside each bubble"
            Segmented { options: [{ value: 3, label: "3" }, { value: 5, label: "5" }, { value: 10, label: "10" }]; value: page.bar.workspacesShown; onPicked: v => page.bar.workspacesShown = v } }
        SettingRow { icon: "sports_esports"; label: "Chomper when switching"; description: "Runs from the old workspace to the new one, then the bubble lights up"
            Switch { checked: page.bar.workspaceChomper; onToggled: page.bar.workspaceChomper = !page.bar.workspaceChomper } }
        SettingRow { icon: "palette"; label: "Workspace icons"; description: "Main app of each workspace"
            Segmented { options: [{ value: "color", label: "Color" }, { value: "mono", label: "Monochrome" }]; value: page.bar.workspaceIcons; onPicked: v => page.bar.workspaceIcons = v } }
        SettingRow { icon: "keyboard_command_key"; label: "While holding Super"; description: "Workspace numbers appear; the app icon can stay in a corner"
            Segmented { options: [{ value: "corner", label: "Icon in corner" }, { value: "hide", label: "Number only" }]; value: page.bar.superIcons; onPicked: v => page.bar.superIcons = v } }
        SettingRow { icon: "title"; label: "App name"; description: "Window class and title"
            Segmented { options: [{ value: "class", label: "Class" }, { value: "classTitle", label: "Class + title" }]; value: page.bar.appName; onPicked: v => page.bar.appName = v } }
        SettingRow { icon: "music_note"; label: "Music"; description: "With the status icons, only while something is playing; a click opens the player"
            Segmented { options: [{ value: "chip", label: "Chip" }, { value: "icon", label: "Icon only" }, { value: "off", label: "In the controls" }]; value: page.bar.mediaMode; onPicked: v => page.bar.mediaMode = v } }
        SettingRow { icon: "graphic_eq"; label: "Media spectrum"; description: "Small live bars next to the song (cava runs only while music plays)"
            Switch { checked: Config.options.media.chipSpectrum; onToggled: Config.options.media.chipSpectrum = !Config.options.media.chipSpectrum } }
        SettingRow { icon: "monitoring"; label: "Resources"; description: "Values shown next to each ring"
            Segmented { options: [{ value: false, label: "Rings" }, { value: true, label: "Rings + %" }]; value: page.bar.resourcesShowValues; onPicked: v => page.bar.resourcesShowValues = v } }
        SettingRow { icon: "wifi"; label: "Status icons"; description: "Mic and audio only when muted (off: always). Recording only while recording."
            Segmented { options: [{ value: true, label: "When muted" }, { value: false, label: "Always" }]
                value: page.bar.statusOnlyWhenMuted; onPicked: v => page.bar.statusOnlyWhenMuted = v } }
    }

    Section {
        icon: "style"; title: "Look"
        SettingRow { divider: false; label: "Style"; description: "Hug: inverted corners so the bar blends into the windows below"
            Segmented { options: [{ value: "hug", label: "Hug" }, { value: "flat", label: "Flat" }, { value: "floating", label: "Floating" }]
                value: page.bar.style; onPicked: v => page.bar.style = v } }
        SettingRow { label: "Corner size"; visible: page.bar.style === "hug"
            ValueSlider { value: page.bar.cornerRadius; from: 6; to: 28; stepSize: 1; suffix: "px"; onMoved: v => page.bar.cornerRadius = v } }
        SettingRow { label: "Height"
            ValueSlider { value: page.bar.height; from: 28; to: 56; stepSize: 1; suffix: "px"; onMoved: v => page.bar.height = v } }
        SettingRow { label: "Auto-hide"; description: "Windows use the whole screen; the bar shows when the mouse touches the top edge, with a panel open or while holding Super"
            Switch { checked: page.bar.autoHide; onToggled: page.bar.autoHide = !page.bar.autoHide } }
    }
}
