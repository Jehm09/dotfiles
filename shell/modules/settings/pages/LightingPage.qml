pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets
import "lighting.js" as Fx

// Lighting (mockup 10): escena, dispositivos, dónde va cada ventilador, pantalla del AIO y lo que hace falta
// instalar. El trabajo lo hace services/Lighting.qml (scripts/lighting/lighting.py).
Page {
    id: page
    title: "Lighting"
    description: "Every RGB light in the PC from one place: Corsair fans and cooler, the motherboard and the memory. Only OpenLinkHub stays running (for the Corsair parts); the board and the memory get their colors once."
    readonly property var cfg: Config.options.lighting
    readonly property var st: Lighting.status
    readonly property var orgbDevices: st?.openrgb?.devices ?? []
    readonly property var board: orgbDevices.find(d => d.kind === "board") ?? null
    readonly property var rams: orgbDevices.filter(d => d.kind === "ram")
    readonly property var lcdMember: Lighting.members.find(m => m.lcd) ?? null
    // Segundos que animan las vistas previas (solo con la página abierta y las luces prendidas)
    property real t: 0
    Timer { interval: 50; repeat: true; running: page.visible && page.cfg.enabled; onTriggered: page.t += 0.05 }
    // Las temperaturas de Resources solo se leen mientras alguien mira (vista previa de la pantalla del AIO)
    Component.onCompleted: { Lighting.watchers++; Resources.detailsWatchers++; }
    Component.onDestruction: { Lighting.watchers--; Resources.detailsWatchers--; }
    function deg(v) { return isNaN(v) ? "—" : String(Math.round(v)); }

    function setScene(key, v) { cfg.scene[key] = v; Lighting.apply(); }
    function pickColor(c) { if (!Fx.COLOR_FX.includes(cfg.scene.fx)) cfg.scene.fx = "static"; setScene("color", c); }
    function setLayout(changes) { cfg.layout = Object.assign({}, cfg.layout, changes); }
    function setSlot(serial, channel, slot) {
        const slots = Object.assign({}, cfg.layout.slots ?? {});
        // Un lugar lo ocupa un solo ventilador
        for (const k in slots) if (slots[k] === slot && slot !== "") delete slots[k];
        slots[serial + ":" + channel] = slot;
        setLayout({ slots });
    }
    function inTerminal(script) {
        Quickshell.execDetached([Config.options.launcher.terminal, "--hold", "bash", "-c", script, "_", Quickshell.shellPath("")]);
    }
    function mb(b) { return Math.round(b / 1048576); }

    headerActions: [
        Label { anchors.verticalCenter: parent.verticalCenter; text: "Lights"; color: Theme.textHi },
        Switch { anchors.verticalCenter: parent.verticalCenter; checked: page.cfg.enabled; onToggled: Lighting.setEnabled(!page.cfg.enabled) }
    ]

    // ---------- piezas ----------
    component Swatch: Rectangle {
        id: sw
        property color tone
        property bool selected: false
        signal picked()
        width: Theme.s(26); height: width; radius: width / 2
        color: tone
        border.width: selected ? Theme.s(2) : 0; border.color: Theme.textHi
        scale: swHover.hovered ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        HoverHandler { id: swHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: sw.picked() }
    }
    component HexBox: Rectangle {
        id: hb
        property string value
        signal done(string hex)
        width: Theme.s(104); height: Theme.s(28); radius: Theme.radiusControl
        color: Theme.layer2; border.width: 1; border.color: hexIn.activeFocus ? Theme.primary : Theme.line
        Rectangle { id: hexDot; x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; width: Theme.s(14); height: width; radius: Theme.s(4); color: hb.value }
        TextInput {
            id: hexIn
            anchors { left: hexDot.right; leftMargin: Theme.s(6); right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
            text: hb.value.toUpperCase(); color: Theme.textHi; font.family: Theme.fontMono; font.pixelSize: Theme.s(12)
            onEditingFinished: { const v = text.trim().replace(/^#?/, "#"); if (/^#[0-9a-fA-F]{6}$/.test(v)) hb.done(v.toLowerCase()); }
        }
    }
    component Chip: Rectangle {
        id: chip
        property string icon
        property string text
        property color tone: Theme.ok
        property bool dim: false
        height: Theme.s(20); width: chipRow.implicitWidth + Theme.s(14); radius: height / 2
        color: dim ? Theme.layer3 : Qt.rgba(tone.r, tone.g, tone.b, 0.14)
        Row {
            id: chipRow
            anchors.centerIn: parent; spacing: Theme.s(4)
            Icon { visible: chip.icon !== ""; text: chip.icon; size: Theme.s(13); color: chip.dim ? Theme.textDim : chip.tone; anchors.verticalCenter: parent.verticalCenter }
            Label { text: chip.text; color: chip.dim ? Theme.textDim : chip.tone; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    // Vista lateral de la PC (frente a la izquierda). Coordenadas del mockup: 360 × 340
    component CasePreview: Rectangle {
        id: cp
        property var layout: ({})
        property var link: ({ fx: "off", color: "#000000" })
        property var boardLook: ({ fx: "off", color: "#000000" })
        property var ramLook: ({ fx: "off", color: "#000000" })
        property real time: 0
        property int speed: 45
        property real glow: 0.8
        property var wp: []
        property string pumpTemp: ""
        readonly property real k: width / 360
        readonly property var fans: {
            const out = [], L = layout;
            for (let i = 0; i < Math.min(3, L.top ?? 0); i++) out.push({ x: 150 + i * 72, y: 46, r: 28 });
            for (let i = 0; i < Math.min(3, L.front ?? 0); i++) out.push({ x: 46, y: 120 + i * 72, r: 28 });
            for (let i = 0; i < Math.min(1, L.rear ?? 0); i++) out.push({ x: 318, y: 124, r: 24 });
            for (let i = 0; i < Math.min(3, L.bottom ?? 0); i++) out.push({ x: 150 + i * 60, y: 306, r: 20 });
            return out;
        }
        function c(look, i, n) { return Fx.led(look.fx, look.color, i, n, time, speed, wp); }
        height: width * 340 / 360
        radius: Theme.radiusCard
        color: Theme.layer2
        Rectangle { x: 10 * cp.k; y: 10 * cp.k; width: 340 * cp.k; height: 320 * cp.k; radius: 10 * cp.k; color: Theme.layer1; border.width: 1; border.color: Theme.line }
        Label { x: 22 * cp.k; y: 30 * cp.k; text: "TOP"; visible: (cp.layout.top ?? 0) > 0; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k); font.letterSpacing: 1 }
        Label { x: 22 * cp.k; y: 76 * cp.k; text: "FRONT"; visible: (cp.layout.front ?? 0) > 0; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k); font.letterSpacing: 1 }
        Label { x: 296 * cp.k; y: 152 * cp.k; text: "REAR"; visible: (cp.layout.rear ?? 0) > 0; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k); font.letterSpacing: 1 }
        Label { x: 22 * cp.k; y: 318 * cp.k - height; visible: (cp.layout.side ?? 0) > 0; text: `+ ${cp.layout.side} ON THE SIDE PANEL`; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k) }
        // placa, GPU, RAM, bomba
        Rectangle { x: 96 * cp.k; y: 96 * cp.k; width: 196 * cp.k; height: 196 * cp.k; radius: 6 * cp.k; color: Qt.darker(Theme.layer2, 1.1); border.width: 1; border.color: Theme.line }
        Rectangle { x: 270 * cp.k; y: 98 * cp.k; width: 18 * cp.k; height: 74 * cp.k; radius: 3 * cp.k; color: cp.c(cp.boardLook, 0, 1) }   // logo ROG de la tapa de I/O, la única luz de la placa
        Rectangle { x: 108 * cp.k; y: 222 * cp.k; width: 150 * cp.k; height: 26 * cp.k; radius: 4 * cp.k; color: Theme.layer3
            Label { anchors.centerIn: parent; text: "GPU · NO RGB"; color: Theme.textDim; font.pixelSize: Math.max(8, 9 * cp.k) } }
        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: (226 + index * 14) * cp.k; y: 120 * cp.k; width: 8 * cp.k; height: 80 * cp.k; radius: 2 * cp.k; color: Theme.layer3
                Rectangle { width: parent.width; height: 14 * cp.k; radius: parent.radius; color: cp.c(cp.ramLook, parent.index, 2) }
            }
        }
        Rectangle { x: 150 * cp.k; y: 130 * cp.k; width: 60 * cp.k; height: width; radius: width / 2; color: "#0b0b10"
            border.width: 3 * cp.k; border.color: cp.c(cp.link, cp.fans.length, cp.fans.length + 1)
            Label { anchors.centerIn: parent; text: cp.pumpTemp; color: Theme.textHi; font.pixelSize: Math.max(9, 13 * cp.k); font.weight: Font.DemiBold } }
        Repeater {
            model: cp.fans
            Rectangle {
                required property var modelData
                required property int index
                x: (modelData.x - modelData.r) * cp.k; y: (modelData.y - modelData.r) * cp.k
                width: modelData.r * 2 * cp.k; height: width; radius: width / 2
                color: "#0d0d12"
                border.width: 4 * cp.k; border.color: cp.c(cp.link, index, cp.fans.length + 1)
                opacity: 0.35 + 0.65 * cp.glow
                Rectangle { anchors.centerIn: parent; width: parent.width * 0.32; height: width; radius: width / 2; color: Theme.layer3 }
            }
        }
    }
    // Una fila de Setup: qué es, cómo está y el botón que lo arregla
    component SetupRow: SettingRow {
        id: sr
        property string state_: ""          // ok | warn | off
        property string chipText
        property string action: ""
        signal acted()
        Row {
            spacing: Theme.s(8)
            Chip { anchors.verticalCenter: parent.verticalCenter; visible: sr.chipText !== ""; text: sr.chipText; icon: sr.state_ === "ok" ? "check" : sr.state_ === "warn" ? "error" : ""
                tone: sr.state_ === "warn" ? Theme.warn : Theme.ok; dim: sr.state_ === "off" }
            BarButton { visible: sr.action !== ""; implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2; onClicked: sr.acted()
                Icon { text: "build"; size: Theme.s(16); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                Label { text: sr.action; anchors.verticalCenter: parent.verticalCenter } }
        }
    }

    // ---------- escena ----------
    Section {
        icon: "auto_awesome"; title: "Scene"; subtitle: "What every device shows, unless it has its own"
        Item {
            width: parent.width; height: Math.max(scenePreview.height, sceneControls.implicitHeight) + Theme.s(8)
            CasePreview {
                id: scenePreview
                y: Theme.s(4); width: Theme.s(300)
                layout: page.cfg.layout; time: page.t; speed: page.cfg.scene.speed; wp: Lighting.wallpaper
                glow: page.cfg.enabled ? page.cfg.scene.brightness / 100 : 0.2
                link: page.cfg.enabled ? Lighting.look("link") : ({ fx: "off", color: "#000" })
                boardLook: page.cfg.enabled ? Lighting.look("board") : ({ fx: "off", color: "#000" })
                ramLook: page.cfg.enabled ? Lighting.look("ram") : ({ fx: "off", color: "#000" })
                pumpTemp: { const p = Lighting.members.find(m => m.pump); return p?.temperature ? `${Math.round(p.temperature)}°` : ""; }
            }
            Column {
                id: sceneControls
                anchors { left: scenePreview.right; leftMargin: Theme.s(16); right: parent.right; top: parent.top; topMargin: Theme.s(4) }
                spacing: Theme.s(10)
                opacity: page.cfg.enabled ? 1 : 0.4
                enabled: page.cfg.enabled
                Grid {
                    id: fxGrid
                    width: parent.width; columns: 4; spacing: Theme.s(8)
                    Repeater {
                        model: Fx.FX
                        Rectangle {
                            id: fxTile
                            required property var modelData
                            readonly property bool on: page.cfg.scene.fx === modelData[0]
                            width: (fxGrid.width - Theme.s(24)) / 4; height: Theme.s(62); radius: Theme.radiusControl
                            color: on ? Theme.primaryContainer : Theme.layer2
                            border.width: Theme.s(2); border.color: on ? Theme.primary : "transparent"
                            Column {
                                anchors.centerIn: parent; spacing: Theme.s(4)
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; text: fxTile.modelData[1]; size: Theme.s(22); color: fxTile.on ? Theme.onPrimaryContainer : Theme.textDim }
                                Label { anchors.horizontalCenter: parent.horizontalCenter; text: fxTile.modelData[2]; font.pixelSize: Theme.s(12); color: fxTile.on ? Theme.onPrimaryContainer : Theme.text }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: page.setScene("fx", fxTile.modelData[0]) }
                        }
                    }
                }
                Label { text: "Color"; color: Theme.textDim; font.pixelSize: Theme.s(12); topPadding: Theme.s(4) }
                Flow {
                    width: parent.width; spacing: Theme.s(8)
                    opacity: Fx.COLOR_FX.includes(page.cfg.scene.fx) ? 1 : 0.4
                    Repeater { model: Lighting.wallpaper
                        Swatch { required property string modelData; tone: modelData; selected: page.cfg.scene.color === modelData; onPicked: page.pickColor(modelData) } }
                    Label { height: Theme.s(26); verticalAlignment: Text.AlignVCenter; text: "from your wallpaper"; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                    Repeater { model: Fx.PRESETS
                        Swatch { required property string modelData; tone: modelData; selected: page.cfg.scene.color === modelData; onPicked: page.pickColor(modelData) } }
                    HexBox { value: page.cfg.scene.color; onDone: hex => page.pickColor(hex) }
                }
                SettingRow { divider: false; label: "Brightness"
                    ValueSlider { value: page.cfg.scene.brightness; from: 0; to: 100; stepSize: 1; suffix: "%"; onMoved: v => page.setScene("brightness", v) } }
                SettingRow { divider: false; label: "Speed"; opacity: Fx.SPEED_FX.includes(page.cfg.scene.fx) ? 1 : 0.4
                    ValueSlider { value: page.cfg.scene.speed; from: 1; to: 100; stepSize: 1; suffix: "%"; onMoved: v => page.setScene("speed", v) } }
            }
        }
    }

    // ---------- dispositivos ----------
    Section {
        icon: "developer_board"; title: "Devices"; subtitle: "Turn off \"Follow scene\" to give one device its own look"
        Repeater {
            model: [
                { key: "link", icon: "mode_fan", name: "Corsair iCUE LINK",
                  sub: Lighting.hubs.length ? `via OpenLinkHub · ${Lighting.hubs[0].product} · ${Lighting.members.length} devices` : "via OpenLinkHub · fans, pump and screen",
                  state: !(page.st?.olh?.installed) ? ["warn", "Not installed"] : !(page.st?.olh?.active) ? ["off", "Stopped"] : Lighting.hubs.length ? ["ok", "Connected"] : ["warn", "Not found"] },
                { key: "board", icon: "developer_board", name: page.board?.name ?? "ASUS motherboard", sub: "via OpenRGB · Aura (ROG logo on the I/O shroud)",
                  state: !(page.st?.openrgb?.installed) ? ["warn", "Not installed"] : page.board ? ["ok", "Connected"] : ["warn", "Not found"] },
                { key: "ram", icon: "memory_alt", name: page.rams.length ? page.rams.map(r => r.name).join(" · ") : "Predator Vesta II DDR5", sub: "via OpenRGB · SMBus",
                  state: !(page.st?.openrgb?.installed) ? ["warn", "Not installed"] : page.rams.length ? ["ok", "Connected"] : ["warn", "Not detected"] }
            ]
            Column {
                id: devRow
                required property var modelData
                required property int index
                readonly property var own: page.cfg.devices[modelData.key] ?? {}
                readonly property bool follow: own.follow !== false
                width: parent.width
                Rectangle { visible: devRow.index > 0; width: parent.width; height: 1; color: Theme.line }
                Item {
                    width: parent.width; height: Math.max(Theme.s(56), devTexts.implicitHeight + Theme.s(20))
                    Icon { id: devIcon; width: Theme.s(36); anchors.verticalCenter: parent.verticalCenter; text: devRow.modelData.icon; size: Theme.s(22); color: Theme.textDim }
                    Column {
                        id: devTexts
                        anchors { left: devIcon.right; leftMargin: Theme.s(8); right: followBtn.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(3)
                        Row { spacing: Theme.s(8)
                            Label { text: devRow.modelData.name; color: Theme.textHi; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                            Chip { anchors.verticalCenter: parent.verticalCenter; text: devRow.modelData.state[1]; icon: devRow.modelData.state[0] === "ok" ? "check" : devRow.modelData.state[0] === "warn" ? "error" : ""
                                tone: devRow.modelData.state[0] === "warn" ? Theme.warn : Theme.ok; dim: devRow.modelData.state[0] === "off" } }
                        Label { width: parent.width; text: devRow.modelData.sub; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                        // Ventiladores de la cadena con su lugar (Layout) y su color actual
                        Flow {
                            width: parent.width; spacing: Theme.s(4); visible: devRow.modelData.key === "link" && Lighting.members.length > 0
                            Repeater {
                                model: devRow.modelData.key === "link" ? Lighting.members : []
                                Rectangle {
                                    id: mem
                                    required property var modelData
                                    required property int index
                                    readonly property string slot: page.cfg.layout.slots?.[modelData.serial + ":" + modelData.channel] ?? ""
                                    height: Theme.s(20); width: memRow.implicitWidth + Theme.s(12); radius: Theme.s(4); color: Theme.layer3
                                    Row { id: memRow; anchors.centerIn: parent; spacing: Theme.s(5)
                                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Theme.s(8); height: width; radius: width / 2
                                            color: page.cfg.enabled ? Fx.led(Lighting.look("link").fx, Lighting.look("link").color, mem.index, Lighting.members.length, page.t, page.cfg.scene.speed, Lighting.wallpaper) : Fx.OFF }
                                        Label { anchors.verticalCenter: parent.verticalCenter; text: mem.slot ? Fx.slotName(mem.slot) : mem.modelData.pump ? "Pump" : `${mem.modelData.channel}`; color: Theme.textDim; font.pixelSize: Theme.s(11) } }
                                }
                            }
                        }
                    }
                    BarButton {
                        id: followBtn
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        implicitHeight: Theme.s(30); padding: Theme.s(8)
                        onClicked: Lighting.setDevice(devRow.modelData.key, { follow: !devRow.follow })
                        Label { text: "Follow scene"; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                        Switch { checked: devRow.follow; anchors.verticalCenter: parent.verticalCenter; onToggled: Lighting.setDevice(devRow.modelData.key, { follow: !devRow.follow }) }
                    }
                }
                // Look propio
                Rectangle {
                    visible: !devRow.follow
                    x: Theme.s(44); width: parent.width - x; height: Theme.s(44); radius: Theme.radiusControl; color: Theme.layer2
                    Row {
                        anchors { left: parent.left; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(10)
                        Label { text: "Own look"; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                        Dropdown {
                            anchors.verticalCenter: parent.verticalCenter; minWidth: Theme.s(150)
                            options: Fx.FX.filter(f => f[0] !== "wallpaper" && f[0] !== "temp").map(f => ({ value: f[0], label: f[2] }))
                            value: devRow.own.fx ?? "static"
                            onPicked: v => Lighting.setDevice(devRow.modelData.key, { fx: v })
                        }
                        Repeater { model: Fx.PRESETS.slice(0, 6)
                            Swatch { required property string modelData; anchors.verticalCenter: parent ? parent.verticalCenter : undefined; width: Theme.s(22); tone: modelData
                                selected: devRow.own.color === modelData; onPicked: Lighting.setDevice(devRow.modelData.key, { color: modelData }) } }
                        HexBox { anchors.verticalCenter: parent ? parent.verticalCenter : undefined; value: devRow.own.color ?? "#ffffff"; onDone: hex => Lighting.setDevice(devRow.modelData.key, { color: hex }) }
                    }
                    Label { anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter } text: "Brightness follows the scene"; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                }
                Item { visible: !devRow.follow; width: 1; height: Theme.s(10) }
            }
        }
    }

    // ---------- layout ----------
    Section {
        icon: "grid_view"; title: "Layout"; subtitle: "Where each fan is in your case, so the preview and the names match it"
        Item {
            width: parent.width; height: Math.max(layoutPreview.height, layoutCol.implicitHeight) + Theme.s(8)
            CasePreview {
                id: layoutPreview
                y: Theme.s(4); width: Theme.s(280)
                layout: page.cfg.layout; time: page.t; speed: page.cfg.scene.speed; wp: Lighting.wallpaper
                link: page.cfg.enabled ? Lighting.look("link") : ({ fx: "off", color: "#000" })
                boardLook: ({ fx: "off", color: "#000" }); ramLook: ({ fx: "off", color: "#000" })
            }
            Column {
                id: layoutCol
                anchors { left: layoutPreview.right; leftMargin: Theme.s(16); right: parent.right; top: parent.top }
                SettingRow { divider: false; label: "Fans per side"; description: "How many LINK fans each side of the case has" }
                Repeater {
                    model: Fx.SIDES
                    SettingRow {
                        required property var modelData
                        label: modelData[1]
                        Segmented {
                            options: Array.from({ length: modelData[2] + 1 }, (_, i) => ({ value: i, label: String(i) }))
                            value: page.cfg.layout[modelData[0]] ?? 0
                            onPicked: v => { const ch = {}; ch[modelData[0]] = v; page.setLayout(ch); }
                        }
                    }
                }
                Label { topPadding: Theme.s(14); bottomPadding: Theme.s(4); text: "Fans on the LINK chain · in the order the hub sees them"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                Label {
                    visible: Lighting.members.length === 0
                    width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; topPadding: Theme.s(6)
                    text: page.st?.olh?.active ? "OpenLinkHub doesn't see a LINK hub." : "Turn Lights on (with OpenLinkHub installed) to see the fans on the chain."
                    color: Theme.textDim
                }
                Repeater {
                    model: Lighting.members
                    SettingRow {
                        id: chainRow
                        required property var modelData
                        required property int index
                        icon: modelData.pump ? "water_drop" : "mode_fan"
                        label: `${index + 1}. ${modelData.name}`
                        Row {
                            spacing: Theme.s(6)
                            Dropdown {
                                anchors.verticalCenter: parent.verticalCenter; minWidth: Theme.s(130)
                                options: ["", ...Fx.slots(page.cfg.layout)].map(v => ({ value: v, label: Fx.slotName(v) }))
                                value: page.cfg.layout.slots?.[chainRow.modelData.serial + ":" + chainRow.modelData.channel] ?? ""
                                onPicked: v => page.setSlot(chainRow.modelData.serial, chainRow.modelData.channel, v)
                            }
                            BarButton { anchors.verticalCenter: parent.verticalCenter; implicitHeight: Theme.s(30); padding: Theme.s(10); baseColor: Theme.layer2
                                tooltip: "Makes this one blink for a moment"
                                onClicked: Lighting.identify(chainRow.modelData.serial, chainRow.modelData.channel)
                                Icon { text: "flare"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                                Label { text: "Identify"; anchors.verticalCenter: parent.verticalCenter } }
                        }
                    }
                }
            }
        }
    }

    // ---------- pantalla del AIO ----------
    Process {
        id: lcdPicker
        command: ["zenity", "--file-selection", "--title=Cooler screen image", "--file-filter=Images and GIFs | *.gif *.png *.jpg *.jpeg *.webp"]
        stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (p.startsWith("/") && page.lcdMember) Lighting.setLcdImage(page.lcdMember.serial, page.lcdMember.channel, p); } }
    }
    Section {
        icon: "radio_button_checked"; title: "Cooler screen"; subtitle: page.lcdMember ? `${page.lcdMember.name} · 480 × 480` : "iCUE LINK AIO LCD · 480 × 480"
        Item {
            width: parent.width; height: Math.max(lcd.height, lcdCol.implicitHeight) + Theme.s(8)
            ClippingRectangle {
                id: lcd
                y: Theme.s(4); x: Theme.s(10)
                width: Theme.s(220); height: width; radius: width / 2
                color: "black"; border.width: Theme.s(9); border.color: "#1d1d24"
                readonly property string mode: page.cfg.lcd.mode
                rotation: page.cfg.lcd.rotation
                opacity: mode === "off" ? 0.4 : 0.3 + 0.7 * page.cfg.lcd.brightness / 100
                AnimatedImage {
                    anchors.fill: parent; visible: lcd.mode === "image"; fillMode: Image.PreserveAspectCrop; cache: false; asynchronous: true
                    playing: visible && page.visible
                    source: lcd.mode === "image" && page.cfg.lcd.image ? "file://" + page.cfg.lcd.image : ""
                }
                Column {
                    anchors.centerIn: parent; visible: lcd.mode !== "image" && lcd.mode !== "off"
                    Label { anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.pixelSize: Theme.s(lcd.mode === "both" ? 32 : 46); font.weight: Font.DemiBold
                        text: lcd.mode === "clock" ? Qt.formatTime(new Date(), "HH:mm")
                            : lcd.mode === "liquid" ? (Lighting.members.find(m => m.pump)?.temperature ?? 0).toFixed(1)
                            : lcd.mode === "cpu" ? page.deg(Resources.cpuTemp) : lcd.mode === "gpu" ? page.deg(Resources.gpuTemp)
                            : `${page.deg(Resources.cpuTemp)} · ${page.deg(Resources.gpuTemp)}` }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; color: "#99aaaa"; font.pixelSize: Theme.s(13); font.letterSpacing: 1
                        text: ({ liquid: "LIQUID °C", cpu: "CPU °C", gpu: "GPU °C", both: "CPU · GPU °C", clock: Qt.formatDate(new Date(), "ddd d MMM").toUpperCase() })[lcd.mode] ?? "" }
                }
            }
            Column {
                id: lcdCol
                anchors { left: lcd.right; leftMargin: Theme.s(28); right: parent.right; top: parent.top }
                spacing: Theme.s(6)
                Label { text: "Show"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
                Flow {
                    width: parent.width; spacing: Theme.s(6)
                    Repeater {
                        model: [["liquid", "water_drop", "Liquid temp"], ["cpu", "memory", "CPU temp"], ["gpu", "developer_board", "GPU temp"], ["both", "monitoring", "CPU + GPU"],
                                ["clock", "schedule", "Clock"], ["image", "gif_box", "Image or GIF"], ["off", "hide_image", "Off"]]
                        Rectangle {
                            id: modeChip
                            required property var modelData
                            readonly property bool on: page.cfg.lcd.mode === modelData[0]
                            height: Theme.s(32); width: modeRow.implicitWidth + Theme.s(24); radius: height / 2
                            color: on ? Theme.primaryContainer : Theme.layer2; border.width: 1; border.color: on ? Theme.primary : "transparent"
                            Row { id: modeRow; anchors.centerIn: parent; spacing: Theme.s(6)
                                Icon { text: modeChip.modelData[1]; size: Theme.s(16); color: modeChip.on ? Theme.onPrimaryContainer : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                                Label { text: modeChip.modelData[2]; font.pixelSize: Theme.s(12.5); color: modeChip.on ? Theme.onPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { if (modeChip.modelData[0] === "image" && !page.cfg.lcd.image) { lcdPicker.running = true; return; } page.cfg.lcd.mode = modeChip.modelData[0]; Lighting.apply(); } }
                        }
                    }
                }
                Rectangle {
                    visible: page.cfg.lcd.mode === "image"
                    width: parent.width; height: Theme.s(60); radius: Theme.radiusControl; color: Theme.layer2
                    ClippingRectangle { id: lcdThumb; x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; width: Theme.s(44); height: width; radius: width / 2; color: Theme.layer3
                        AnimatedImage { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; cache: false; playing: false; asynchronous: true
                            source: page.cfg.lcd.image ? "file://" + page.cfg.lcd.image : "" } }
                    Column {
                        anchors { left: lcdThumb.right; leftMargin: Theme.s(10); right: lcdPick.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        Label { width: parent.width; text: page.cfg.lcd.image.split("/").pop() || "No image yet"; color: Theme.textHi }
                        Label { width: parent.width; text: "Converted once to 480 × 480 (under 5 MB) for the screen"; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                    }
                    BarButton { id: lcdPick; anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                        implicitHeight: Theme.s(30); padding: Theme.s(10); baseColor: Theme.layer3; enabled: !lcdPicker.running && !!page.lcdMember
                        onClicked: lcdPicker.running = true
                        Icon { text: "folder_open"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "Choose…"; anchors.verticalCenter: parent.verticalCenter } }
                }
                SettingRow { label: "Rotation"; description: "If the cooler is mounted sideways"
                    Segmented { options: [0, 90, 180, 270].map(v => ({ value: v, label: v + "°" })); value: page.cfg.lcd.rotation
                        onPicked: v => { page.cfg.lcd.rotation = v; Lighting.apply(); } } }
                SettingRow { label: "Screen brightness"
                    ValueSlider { value: page.cfg.lcd.brightness; from: 0; to: 100; stepSize: 1; suffix: "%"; onMoved: v => { page.cfg.lcd.brightness = v; Lighting.apply(); } } }
            }
        }
    }

    // ---------- setup ----------
    Section {
        icon: "build"; title: "Setup"; subtitle: "What the page needs; each fix opens a terminal so you see what it runs"
        SetupRow {
            divider: false; icon: "memory"; label: "OpenRGB"
            description: "Motherboard (ASUS Aura) and memory · applies the colors and exits, nothing stays running"
            state_: page.st?.openrgb?.installed ? "ok" : "warn"; chipText: page.st ? (page.st.openrgb.installed ? "Installed" : "Missing") : ""
            action: page.st && !page.st.openrgb.installed ? "Install" : ""
            onActed: page.inTerminal("sudo pacman -S --needed openrgb")
        }
        SetupRow {
            icon: "mode_fan"; label: "OpenLinkHub"
            description: "Corsair iCUE LINK hub, fans, pump and screen · 127.0.0.1:27003 · stops when Lights is off"
            readonly property var olh: page.st?.olh ?? null
            state_: !olh ? "" : !olh.installed ? "warn" : olh.active ? "ok" : "off"
            chipText: !olh ? "" : !olh.installed ? "Missing" : olh.active ? `Running · ${page.mb(olh.memory)} MB · ${olh.cpu.toFixed(1)} % CPU` : "Stopped"
            action: olh && !olh.installed ? "Install" : ""
            onActed: page.inTerminal("if command -v paru >/dev/null; then paru -S --needed openlinkhub-bin; else yay -S --needed openlinkhub-bin; fi")
        }
        SetupRow {
            icon: "key"; label: "No password for the switch"
            description: "Lets \"Lights\" start and stop OpenLinkHub (polkit rule, only that service)"
            state_: page.st?.polkit ? "ok" : "warn"; chipText: page.st ? (page.st.polkit ? "OK" : "Missing") : ""
            action: page.st && !page.st.polkit ? "Fix" : ""
            onActed: page.inTerminal('sudo install -Dm644 "$(readlink -f "$1")/../packages/polkit/50-shell-lighting.rules" /etc/polkit-1/rules.d/50-shell-lighting.rules && echo Done')
        }
        SetupRow {
            icon: "sd_card"; label: "Memory access"
            description: "The RAM lights are on the SMBus: needs i2c-dev loaded at boot and access to /dev/i2c-*"
            state_: page.st?.i2c?.access ? "ok" : "warn"; chipText: page.st ? (page.st.i2c.access ? "OK" : "Missing") : ""
            action: page.st && !page.st.i2c.access ? "Fix" : ""
            onActed: page.inTerminal('sudo install -Dm644 "$(readlink -f "$1")/../packages/modules-load/i2c-dev.conf" /etc/modules-load.d/i2c-dev.conf && sudo modprobe i2c-dev && echo Done')
        }
        SetupRow {
            icon: "search"; label: "Board and memory"
            description: "OpenRGB looks for them once and remembers; look again after changing hardware"
            state_: page.board ? "ok" : "warn"; chipText: page.st?.openrgb?.installed ? `${page.board ? 1 : 0} board · ${page.rams.length} RAM` : ""
            action: page.st?.openrgb?.installed ? "Detect again" : ""
            onActed: Lighting.rescan()
        }
    }
}
