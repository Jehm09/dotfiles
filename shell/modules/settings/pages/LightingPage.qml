pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets
import "lightingfx.js" as Fx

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
    // Colores de la escena (mockup 27 A): 1, 2 (o Auto) y 3–4 de Gradient. slot = cuál edita el selector
    property int slot: 0
    readonly property int colorCount: Fx.colorCount(cfg.scene.fx)
    readonly property var extra: Array.from(cfg.scene.stops ?? [])
    readonly property int slotsShown: colorCount === 4 && cfg.scene.color2 !== "" ? 2 + extra.length : Math.max(1, Math.min(2, colorCount))
    onSlotsShownChanged: if (slot >= slotsShown) slot = 0
    function slotValue(i) { return i === 0 ? cfg.scene.color : i === 1 ? cfg.scene.color2 : (extra[i - 2] ?? ""); }
    function setSlot(i, v) {
        if (i === 0) return pickColor(v);
        if (i === 1) { setScene("color2", v); if (v === "") setScene("stops", []); return; }
        const list = extra.slice();
        list[i - 2] = v;
        setScene("stops", list);
    }
    function addSlot() { const list = extra.slice(); list.push(Lighting.wallpaper[2] ?? "#ffffff"); setScene("stops", list); slot = 1 + list.length; }
    function removeSlot(i) { const list = extra.slice(); list.splice(i - 2, 1); slot = 0; setScene("stops", list); }
    function colorName(v) {
        if (v === "") return "Auto";
        if (String(v).startsWith("wp:")) return "Wallpaper " + ["primary", "secondary", "tertiary"][Number(v.slice(3))];
        const i = Fx.PRESETS.indexOf(v);
        return i >= 0 ? Fx.PRESET_NAMES[i] : String(v).toUpperCase();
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
        // Music: nivel de lo que suena (undefined = la vista previa lo inventa)
        property var level: undefined
        readonly property real k: width / 360
        readonly property var fans: {
            const out = [], L = layout;
            for (let i = 0; i < Math.min(3, L.top ?? 0); i++) out.push({ x: 210 - i * 72, y: 46, r: 28, slot: `top-${i + 1}` });
            for (let i = 0; i < Math.min(3, L.front ?? 0); i++) out.push({ x: 314, y: 120 + i * 72, r: 28, slot: `front-${i + 1}` });
            for (let i = 0; i < Math.min(1, L.rear ?? 0); i++) out.push({ x: 42, y: 124, r: 24, slot: "rear-1" });
            for (let i = 0; i < Math.min(3, L.bottom ?? 0); i++) out.push({ x: 210 - i * 60, y: 306, r: 20, slot: `bottom-${i + 1}` });
            return out;
        }
        function c(look, i, n) { return Fx.led(look.fx, look.color, i, n, time, speed, wp); }
        height: width * 340 / 360
        radius: Theme.radiusCard
        color: Theme.layer2
        Rectangle { x: 10 * cp.k; y: 10 * cp.k; width: 340 * cp.k; height: 320 * cp.k; radius: 10 * cp.k; color: Theme.layer1; border.width: 1; border.color: Theme.line }
        Label { x: 338 * cp.k - width; y: 30 * cp.k; text: "TOP"; visible: (cp.layout.top ?? 0) > 0; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k); font.letterSpacing: 1 }
        Label { x: 338 * cp.k - width; y: 76 * cp.k; text: "FRONT"; visible: (cp.layout.front ?? 0) > 0; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k); font.letterSpacing: 1 }
        Label { x: 22 * cp.k; y: 152 * cp.k; text: "REAR"; visible: (cp.layout.rear ?? 0) > 0; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k); font.letterSpacing: 1 }
        Label { x: 22 * cp.k; y: 318 * cp.k - height; visible: (cp.layout.side ?? 0) > 0; text: `+ ${cp.layout.side} ON THE SIDE PANEL`; color: Theme.textDim; font.pixelSize: Math.max(8, 9.5 * cp.k) }
        // placa, GPU, RAM, bomba. Vista por el vidrio lateral: frente a la derecha, trasera (tapa de I/O) a la izquierda
        Rectangle { x: 68 * cp.k; y: 96 * cp.k; width: 196 * cp.k; height: 196 * cp.k; radius: 6 * cp.k; color: Qt.darker(Theme.layer2, 1.1); border.width: 1; border.color: Theme.line }
        Rectangle { x: 72 * cp.k; y: 98 * cp.k; width: 18 * cp.k; height: 74 * cp.k; radius: 3 * cp.k; color: cp.c(cp.boardLook, 0, 1) }   // logo ROG de la tapa de I/O, la única luz de la placa
        Rectangle { x: 102 * cp.k; y: 222 * cp.k; width: 150 * cp.k; height: 26 * cp.k; radius: 4 * cp.k; color: Theme.layer3
            Label { anchors.centerIn: parent; text: "GPU · NO RGB"; color: Theme.textDim; font.pixelSize: Math.max(8, 9 * cp.k) } }
        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: (226 + index * 14) * cp.k; y: 120 * cp.k; width: 8 * cp.k; height: 80 * cp.k; radius: 2 * cp.k; color: Theme.layer3
                Rectangle { width: parent.width; height: 14 * cp.k; radius: parent.radius; color: cp.c(cp.ramLook, parent.index, 2) }
            }
        }
        LedRing { preview: cp; fan: 99; slot: "pump"; x: 150 * cp.k; y: 130 * cp.k; width: 60 * cp.k; thickness: 3 * cp.k; color: "#0b0b10"; hub: false
            Label { anchors.centerIn: parent; text: cp.pumpTemp; color: Theme.textHi; font.pixelSize: Math.max(9, 13 * cp.k); font.weight: Font.DemiBold } }
        Repeater {
            model: cp.fans
            LedRing {
                required property var modelData
                required property int index
                preview: cp; fan: index; slot: modelData.slot
                x: (modelData.x - modelData.r) * cp.k; y: (modelData.y - modelData.r) * cp.k
                width: modelData.r * 2 * cp.k; thickness: 4 * cp.k
            }
        }
    }
    // Una fila de Setup: qué es, cómo está y el botón que lo arregla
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
                pumpTemp: { const p = Lighting.members.find(m => m.pump); return Lighting.sensorError ? "!" : p?.temperature ? `${Math.round(p.temperature)}°` : ""; }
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
                            width: (fxGrid.width - Theme.s(24)) / 4; height: Theme.s(58); radius: Theme.radiusControl
                            color: on ? Theme.primaryContainer : Theme.layer2
                            border.width: Theme.s(2); border.color: on ? Theme.primary : "transparent"
                            Column {
                                anchors.centerIn: parent; spacing: Theme.s(4)
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; text: fxTile.modelData[1]; size: Theme.s(22); color: fxTile.on ? Theme.textOnPrimaryContainer : Theme.textDim }
                                Label { anchors.horizontalCenter: parent.horizontalCenter; text: fxTile.modelData[2]; font.pixelSize: Theme.s(12); color: fxTile.on ? Theme.textOnPrimaryContainer : Theme.text }
                            }
                            // Cuántos colores tuyos usa (los de arcoíris no usan ninguno)
                            Row {
                                anchors { right: parent.right; top: parent.top; margins: Theme.s(6) }
                                spacing: Theme.s(2)
                                Repeater {
                                    model: Math.min(2, Fx.colorCount(fxTile.modelData[0]))
                                    Rectangle {
                                        required property int index
                                        readonly property string value: index === 0 ? page.cfg.scene.color : page.cfg.scene.color2
                                        width: Theme.s(7); height: width; radius: width / 2
                                        color: value === "" ? "transparent" : Lighting.resolve(value)
                                        border.width: 1; border.color: value === "" ? Theme.textDim : Qt.rgba(0, 0, 0, 0.4)
                                    }
                                }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: page.setScene("fx", fxTile.modelData[0]) }
                        }
                    }
                }
                SettingRow { divider: false; label: "Brightness"
                    ValueSlider { value: page.cfg.scene.brightness; from: 0; to: 100; stepSize: 1; suffix: "%"; onMoved: v => page.setScene("brightness", v) } }
                SettingRow { divider: false; label: "Speed"; opacity: Fx.SPEED_FX.includes(page.cfg.scene.fx) ? 1 : 0.4
                    ValueSlider { value: page.cfg.scene.speed; from: 1; to: 100; stepSize: 1; suffix: "%"; onMoved: v => page.setScene("speed", v) } }
            }
        }
        // Colores de la escena (mockups 15 A y 27 A)
        Column {
            width: parent.width; spacing: Theme.s(12); topPadding: Theme.s(6)
            opacity: page.cfg.enabled ? (page.colorCount > 0 ? 1 : 0.55) : 0.4
            enabled: page.cfg.enabled
            Behavior on opacity { NumberAnimation { duration: 150 } }
            Rectangle { width: parent.width; height: 1; color: Theme.line }
            Row {
                spacing: Theme.s(10)
                Icon { text: "palette"; size: Theme.s(18); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                Label { text: "Colors"; color: Theme.textHi; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.colorCount === 0 ? "This effect makes its own colors"
                        : page.colorCount === 1 ? "This effect uses one color"
                        : page.colorCount === 4 ? "Gradient flows through up to 4 colors · Color 2 on Auto picks them for you"
                        : "Color 2 on Auto picks one that suits the effect"
                    color: Theme.textDim; font.pixelSize: Theme.s(12)
                }
            }
            // Color 1, 2 (o Auto), 3 y 4
            Row {
                spacing: Theme.s(10)
                Repeater {
                    model: page.slotsShown
                    Rectangle {
                        id: slotCard
                        required property int index
                        readonly property string value: page.slotValue(index)
                        readonly property bool on: page.slot === index
                        width: Theme.s(150); height: Theme.s(50); radius: Theme.radiusControl
                        color: Theme.layer2; border.width: Theme.s(2); border.color: on ? Theme.primary : "transparent"
                        Row {
                            x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(9)
                            Rectangle {
                                width: Theme.s(30); height: width; radius: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                                color: slotCard.value === "" ? "transparent" : Lighting.resolve(slotCard.value)
                                border.width: slotCard.value === "" ? 1 : 0; border.color: Theme.textDim
                                Behavior on color { ColorAnimation { duration: 250 } }
                                Icon { visible: slotCard.value === ""; anchors.centerIn: parent; text: "auto_fix"; size: Theme.s(16); color: Theme.textDim }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                Label { text: `Color ${slotCard.index + 1}`; color: Theme.textHi; font.pixelSize: Theme.s(12); font.weight: Font.Medium }
                                Label { text: page.colorName(slotCard.value); color: Theme.textDim; font.pixelSize: Theme.s(11); width: Theme.s(80); elide: Text.ElideRight }
                            }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: page.slot = slotCard.index }
                        // Los colores 3 y 4 de Gradient se pueden quitar
                        BarButton {
                            visible: slotCard.index >= 2
                            anchors { right: parent.right; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
                            implicitWidth: Theme.s(24); implicitHeight: Theme.s(24); tooltip: "Remove"
                            onClicked: page.removeSlot(slotCard.index)
                            Icon { text: "close"; size: Theme.s(15); color: Theme.textDim }
                        }
                    }
                }
                Rectangle {
                    visible: page.colorCount === 4 && page.cfg.scene.color2 !== "" && page.extra.length < 2
                    width: Theme.s(120); height: Theme.s(50); radius: Theme.radiusControl
                    color: "transparent"; border.width: 1; border.color: Theme.outline
                    Row {
                        anchors.centerIn: parent; spacing: Theme.s(6)
                        Icon { text: "add"; size: Theme.s(16); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: `Color ${3 + page.extra.length}`; color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: page.addSlot() }
                }
            }
            // Pares que combinan bien
            Column {
                visible: page.colorCount >= 2
                width: parent.width; spacing: Theme.s(8)
                Label { text: "PAIRS THAT WORK WELL"; color: Theme.outline; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
                Flow {
                    width: parent.width; spacing: Theme.s(8)
                    Repeater {
                        model: Fx.PAIRS
                        Rectangle {
                            id: pair
                            required property var modelData
                            readonly property bool on: page.cfg.scene.color === modelData[1] && page.cfg.scene.color2 === modelData[2]
                            height: Theme.s(30); width: pairRow.implicitWidth + Theme.s(18); radius: height / 2
                            color: Theme.layer2; border.width: 1; border.color: on ? Theme.primary : Theme.line
                            Row {
                                id: pairRow
                                x: Theme.s(6); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(7)
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    Rectangle { width: Theme.s(16); height: Theme.s(16); topLeftRadius: height / 2; bottomLeftRadius: height / 2; color: Lighting.resolve(pair.modelData[1]) }
                                    Rectangle { width: Theme.s(16); height: Theme.s(16); topRightRadius: height / 2; bottomRightRadius: height / 2; color: Lighting.resolve(pair.modelData[2]) }
                                }
                                Label { text: pair.modelData[0]; color: pair.on ? Theme.textHi : Theme.text; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                            }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { page.cfg.scene.color = pair.modelData[1]; page.cfg.scene.stops = []; page.setScene("color2", pair.modelData[2]); } }
                        }
                    }
                }
            }
            LightingColorPicker {
                width: parent.width; showCurrent: false
                allowAuto: page.slot === 1
                value: page.slotValue(page.slot)
                onPicked: v => page.setSlot(page.slot, v)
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
                                            color: page.cfg.enabled ? Fx.ring(Lighting.look("link"), 0, 24, page.t, page.cfg.scene.speed, Lighting.wallpaper) : Fx.OFF }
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
                    x: Theme.s(44); width: parent.width - x; height: ownCol.implicitHeight + Theme.s(24); radius: Theme.radiusControl; color: Theme.layer2
                    Column {
                        id: ownCol
                        x: Theme.s(12); y: Theme.s(12); width: parent.width - Theme.s(24); spacing: Theme.s(12)
                        Item {
                            width: parent.width; height: Theme.s(30)
                            Row {
                                anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(10)
                                Label { text: "Own look"; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                                Dropdown {
                                    anchors.verticalCenter: parent.verticalCenter; minWidth: Theme.s(150)
                                    options: Fx.FX.filter(f => !["wallpaper", "temp", "liquid"].includes(f[0])).map(f => ({ value: f[0], label: f[2] }))
                                    value: devRow.own.fx ?? "static"
                                    onPicked: v => Lighting.setDevice(devRow.modelData.key, { fx: v })
                                }
                            }
                            Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "Brightness follows the scene"; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                        }
                        LightingColorPicker {
                            width: parent.width; showCurrent: false
                            value: devRow.own.color ?? "#ffffff"
                            onPicked: v => Lighting.setDevice(devRow.modelData.key, { color: v })
                        }
                    }
                }
                Item { visible: !devRow.follow; width: 1; height: Theme.s(10) }
                // Velocidad de ventiladores y bomba (perfil de OpenLinkHub)
                Rectangle {
                    id: fanRow
                    readonly property var fanMembers: Lighting.members.filter(m => !m.pump && m.rpm > 0)
                    readonly property var pump: Lighting.members.find(m => m.pump) ?? null
                    visible: devRow.modelData.key === "link"
                    x: Theme.s(44); width: parent.width - x; height: Theme.s(44); radius: Theme.radiusControl; color: Theme.layer2
                    Row {
                        anchors { left: parent.left; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(10)
                        Label { text: "Fan speed"; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                        Segmented {
                            anchors.verticalCenter: parent.verticalCenter
                            options: ["Quiet", "Balanced", "Performance", "Custom"]
                            value: page.cfg.fans
                            onPicked: v => Lighting.setFans(v)
                        }
                    }
                    Label {
                        anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        visible: fanRow.fanMembers.length > 0
                        text: Lighting.sensorError ? (Lighting.healing ? "Sensor error · restarting OpenLinkHub…" : "Sensor error · readings from the hub are wrong")
                            : `Fans ${Math.round(fanRow.fanMembers.reduce((a, m) => a + m.rpm, 0) / Math.max(1, fanRow.fanMembers.length))} RPM`
                            + (fanRow.pump ? ` · pump ${fanRow.pump.rpm} RPM · liquid ${(fanRow.pump.temperature ?? 0).toFixed(1)} °C` : "")
                        color: Lighting.sensorError ? Theme.error : Theme.textDim; font.pixelSize: Theme.s(11.5)
                    }
                }
                Item { visible: devRow.modelData.key === "link"; width: 1; height: Theme.s(8) }
                // La curva del perfil elegido; con Custom se edita (mockup 30)
                Loader {
                    active: devRow.modelData.key === "link"
                    visible: active
                    x: Theme.s(44); width: parent.width - x
                    sourceComponent: FanCurveEditor { preset: page.cfg.fans === "Custom" ? "" : page.cfg.fans }
                }
                Item { visible: devRow.modelData.key === "link"; width: 1; height: Theme.s(10) }
            }
        }
    }

    // ---------- layout (mockup 16) ----------
    Section {
        icon: "grid_view"; title: "Layout"; subtitle: "Where each fan is in your case, so the preview and the names match it"
        LightingLayout { width: parent.width }
    }

    // ---------- pantalla del AIO ----------
    Process {
        id: lcdPicker
        command: ["zenity", "--file-selection", "--title=Cooler screen image", "--file-filter=Images and GIFs | *.gif *.png *.jpg *.jpeg *.webp"]
        stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (p.startsWith("/") && page.lcdMember) cropModal.openFor(p); } }
    }
    LcdCropModal { id: cropModal; member: page.lcdMember }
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
                LcdImage {
                    anchors.fill: parent; visible: lcd.mode === "image"
                    playing: visible && page.visible
                    // Lo que de verdad quedó en la pantalla; si todavía no hay copia, el original con su encuadre
                    path: lcd.mode === "image" ? page.cfg.lcd.shown : ""
                    fallback: lcd.mode === "image" ? page.cfg.lcd.image : ""; fallbackCrop: page.cfg.lcd.crop
                }
                Column {
                    anchors.centerIn: parent; visible: lcd.mode !== "image" && lcd.mode !== "off"
                    Label { anchors.horizontalCenter: parent.horizontalCenter; color: "white"; font.pixelSize: Theme.s(lcd.mode === "both" ? 32 : 46); font.weight: Font.DemiBold
                        text: lcd.mode === "clock" ? Qt.formatTime(new Date(), "HH:mm")
                            : lcd.mode === "liquid" ? (Lighting.sensorError ? "--" : (Lighting.members.find(m => m.pump)?.temperature ?? 0).toFixed(1))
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
                                Icon { text: modeChip.modelData[1]; size: Theme.s(16); color: modeChip.on ? Theme.textOnPrimaryContainer : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                                Label { text: modeChip.modelData[2]; font.pixelSize: Theme.s(12.5); color: modeChip.on ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter } }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { if (modeChip.modelData[0] === "image" && !page.cfg.lcd.image) { lcdPicker.running = true; return; } page.cfg.lcd.mode = modeChip.modelData[0]; Lighting.apply(); } }
                        }
                    }
                }
                Rectangle {
                    visible: page.cfg.lcd.mode === "image"
                    width: parent.width; height: Theme.s(60); radius: Theme.radiusControl; color: Theme.layer2
                    ClippingRectangle { id: lcdThumb; x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; width: Theme.s(44); height: width; radius: width / 2; color: Theme.layer3
                        LcdImage { anchors.fill: parent; playing: false; path: page.cfg.lcd.shown; fallback: page.cfg.lcd.image; fallbackCrop: page.cfg.lcd.crop } }
                    Column {
                        anchors { left: lcdThumb.right; leftMargin: Theme.s(10); right: lcdAdjust.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        Label { width: parent.width; text: page.cfg.lcd.image.split("/").pop() || "No image yet"; color: Theme.textHi }
                        Label { width: parent.width; text: "Framed and converted once to 480 × 480 (under 5 MB)"; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                    }
                    BarButton { id: lcdAdjust; anchors { right: lcdPick.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                        visible: page.cfg.lcd.image !== ""
                        implicitHeight: Theme.s(30); padding: Theme.s(10); baseColor: Theme.layer3; enabled: !!page.lcdMember
                        onClicked: cropModal.openFor(page.cfg.lcd.image, page.cfg.lcd.crop, page.cfg.lcd.clip)
                        Icon { text: "crop"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "Adjust…"; anchors.verticalCenter: parent.verticalCenter } }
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

    // ---------- alertas de temperatura (mockup 27 B) ----------
    readonly property var alerts: cfg.alerts
    property bool setupOpen: false
    readonly property var levelColors: ["#e0af68", "#ff8a1e", "#f7768e", "#c0283c"]
    readonly property var actionInfo: ({
        fans: ["mode_fan", "Max cooling", false], lights: ["lightbulb", "Red lights", true],
        notify: ["notifications", "Notify", false], notifySound: ["notifications_active", "Notify + sound", false],
        log: ["description", "Write to log", false], shutdown: ["power_settings_new", "Shut down after 5 s", true] })
    readonly property var actionOrder: ["fans", "lights", "notify", "notifySound", "log", "shutdown"]
    function setLevel(i, key, v) {
        const list = JSON.parse(JSON.stringify(Array.from(alerts.levels)));
        list[i][key] = v;
        alerts.levels = list;
    }
    function toggleAction(i, a) {
        const acts = Array.from(alerts.levels[i].actions ?? []);
        const k = acts.indexOf(a);
        if (k >= 0) acts.splice(k, 1); else acts.push(a);
        setLevel(i, "actions", acts.sort((x, y) => actionOrder.indexOf(x) - actionOrder.indexOf(y)));
    }
    FileView { id: cpuInfo; path: "/proc/cpuinfo"; blockLoading: true }
    readonly property string cpuName: (cpuInfo.text().match(/model name\s*:\s*(.+)/)?.[1] ?? "").replace(/^AMD\s+|^Intel\(R\)\s+Core\(TM\)\s+/, "").replace(/\s+\d+-Core Processor$/, "")
    readonly property var pumpMember: Lighting.members.find(m => m.pump) ?? null


    Section {
        icon: "device_thermostat"; title: "Temperature alerts"
        subtitle: "What the PC does when it gets hot · checked every 2 s"
        actions: [ Switch { checked: page.alerts.enabled; onToggled: page.alerts.enabled = !page.alerts.enabled } ]
        Column {
            width: parent.width; spacing: Theme.s(10)
            opacity: page.alerts.enabled ? 1 : 0.45
            Behavior on opacity { NumberAnimation { duration: 150 } }

            // Temperaturas ahora y en qué nivel está cada una
            Row {
                width: parent.width; spacing: Theme.s(10)
                Repeater {
                    model: [["memory", "CPU", page.cpuName, Thermal.cpu, "cpu"],
                            ["developer_board", "GPU", Resources.gpuName, Thermal.gpu, "gpu"],
                            ["water_drop", "Liquid", page.pumpMember ? page.pumpMember.name.replace(/^iCUE LINK\s+/, "").replace(/\s+LCD$/, "") : (page.cfg.enabled ? "" : "needs Lights on"), Thermal.liquid, "liquid"]]
                    Rectangle {
                        id: tcard
                        required property var modelData
                        // El nivel más alto cuyo número ya pasó este sensor
                        readonly property int lv: {
                            let out = -1;
                            Thermal.levels.forEach((l, i) => { if (l[tcard.modelData[4]] > 0 && tcard.modelData[3] >= l[tcard.modelData[4]]) out = i; });
                            return out;
                        }
                        width: (parent.width - Theme.s(20)) / 3; height: Theme.s(58); radius: Theme.radiusControl; color: Theme.layer2
                        Icon { id: tIcon; x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter; text: tcard.modelData[0]; size: Theme.s(22); color: Theme.primary }
                        Column {
                            anchors { left: tIcon.right; leftMargin: Theme.s(10); right: tChip.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                            Label { text: isNaN(tcard.modelData[3]) ? "—" : `${Math.round(tcard.modelData[3])}°`; color: Theme.textHi; font.pixelSize: Theme.s(20); font.weight: Font.DemiBold }
                            Label { width: parent.width; elide: Text.ElideRight; text: tcard.modelData[1] + (tcard.modelData[2] ? " · " + tcard.modelData[2] : ""); color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                        }
                        Chip {
                            id: tChip
                            anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                            visible: !isNaN(tcard.modelData[3])
                            text: tcard.lv >= 0 ? Thermal.levels[tcard.lv].name : "Normal"
                            tone: tcard.lv >= 0 ? page.levelColors[tcard.lv] : Theme.ok
                        }
                    }
                }
            }

            // Cómo se movieron en las últimas horas o días (mockup 31)
            TemperatureHistory { width: parent.width; levelColors: page.levelColors }

            Label { topPadding: Theme.s(6); text: "LEVELS · EACH ONE STARTS WHEN ANY SENSOR STAYS ABOVE ITS NUMBER FOR THE TIME SHOWN"; color: Theme.outline; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
            Label { width: parent.width; wrapMode: Text.Wrap; text: "A Ryzen 9000 runs up to ~95 °C under heavy load by design, so nothing starts there."; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
            // Cabecera y filas de la tabla: mismas columnas
            Row {
                x: Theme.s(12); spacing: Theme.s(8)
                Repeater {
                    model: [["LEVEL", 108], ["CPU", 60], ["GPU", 60], ["LIQUID", 60], ["FOR", 60], ["THEN", 200]]
                    Label { required property var modelData; required property int index; width: Theme.s(modelData[1]); text: modelData[0]
                        horizontalAlignment: index >= 1 && index <= 4 ? Text.AlignHCenter : Text.AlignLeft
                        color: Theme.outline; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
                }
            }
            Repeater {
                model: page.alerts.levels.length
                Rectangle {
                    id: lvRow
                    required property int index
                    readonly property var lv: page.alerts.levels[index]
                    readonly property bool active: Thermal.level === index
                    width: parent.width; height: Math.max(Theme.s(46), lvActs.implicitHeight + Theme.s(16)); radius: Theme.radiusControl
                    color: active ? Qt.rgba(Qt.color(page.levelColors[index]).r, Qt.color(page.levelColors[index]).g, Qt.color(page.levelColors[index]).b, 0.14) : Theme.layer2
                    Row {
                        x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(8)
                        Row {
                            width: Theme.s(108); spacing: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                            Rectangle { width: Theme.s(10); height: width; radius: width / 2; color: page.levelColors[lvRow.index]; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: lvRow.lv.name; color: Theme.textHi; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                        }
                        AlertNumberField { anchors.verticalCenter: parent.verticalCenter; value: lvRow.lv.cpu ?? 0; onEdited: v => page.setLevel(lvRow.index, "cpu", v) }
                        AlertNumberField { anchors.verticalCenter: parent.verticalCenter; value: lvRow.lv.gpu ?? 0; onEdited: v => page.setLevel(lvRow.index, "gpu", v) }
                        AlertNumberField { anchors.verticalCenter: parent.verticalCenter; value: lvRow.lv.liquid ?? 0; onEdited: v => page.setLevel(lvRow.index, "liquid", v) }
                        AlertNumberField { anchors.verticalCenter: parent.verticalCenter; value: lvRow.lv.hold ?? 0; suffix: "s"; onEdited: v => page.setLevel(lvRow.index, "hold", v) }
                        Flow {
                            id: lvActs
                            width: lvRow.width - Theme.s(12 + 108 + 60 * 4 + 8 * 5 + 12); spacing: Theme.s(5)
                            anchors.verticalCenter: parent.verticalCenter
                            Repeater {
                                model: lvRow.lv.actions ?? []
                                AlertActionChip { required property string modelData; action: modelData; info_: page.actionInfo; onClicked: page.toggleAction(lvRow.index, modelData) }
                            }
                            AlertActionAdd {
                                info: page.actionInfo
                                missing: page.actionOrder.filter(a => !(lvRow.lv.actions ?? []).includes(a))
                                onChosen: a => page.toggleAction(lvRow.index, a)
                            }
                        }
                    }
                }
            }
            // Probar un nivel (izquierda) y lo secundario, sin fondo, a la derecha
            Item {
                width: parent.width; height: Theme.s(32)
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.s(6)
                    Label { text: "Try"; color: Theme.textDim; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter; rightPadding: Theme.s(4) }
                    Repeater {
                        model: page.alerts.levels
                        BarButton {
                            id: tryBtn
                            required property var modelData
                            required property int index
                            readonly property bool testing: Thermal.simLevel === index
                            readonly property color tone: page.levelColors[index] ?? Theme.error
                            implicitHeight: Theme.s(30); padding: Theme.s(12); radius: height / 2
                            baseColor: testing ? Qt.rgba(tone.r, tone.g, tone.b, 0.22) : Theme.layer2
                            border.width: testing ? 1 : 0; border.color: tone
                            tooltip: testing ? "Stop the test" : `Show ${modelData.name} for 10 s` + (index === page.alerts.levels.length - 1 ? " (only the countdown, nothing turns off)" : "")
                            onClicked: testing ? Thermal.endTry() : Thermal.tryLevel(index)
                            Rectangle { visible: !tryBtn.testing; width: Theme.s(8); height: width; radius: width / 2; color: tryBtn.tone; anchors.verticalCenter: parent.verticalCenter }
                            Icon { visible: tryBtn.testing; text: "stop"; size: Theme.s(15); color: tryBtn.tone; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: tryBtn.modelData.name; font.pixelSize: Theme.s(12.5); color: tryBtn.testing ? tryBtn.tone : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }
                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: Theme.s(2)
                    ActionButton { icon: "description"; text: "Open log"; baseColor: "transparent"; onClicked: Thermal.openLog() }
                    ActionButton { icon: "restart_alt"; text: "Reset"; baseColor: "transparent"; tooltip: "Put the default levels back"
                        onClicked: page.alerts.levels = page.defaultLevels }
                }
            }
            Label {
                width: parent.width; wrapMode: Text.Wrap
                text: Thermal.simulating ? `Showing ${Thermal.levels[Thermal.simLevel]?.name ?? ""} for 10 s with fake temperatures · click it again to stop`
                                         : "Shows a level for 10 s with fake temperatures, nothing really heats up. Emergency only shows the countdown."
                color: Theme.textDim; font.pixelSize: Theme.s(11.5)
            }

            Label { topPadding: Theme.s(6); text: "BEHAVIOUR"; color: Theme.outline; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: 0.8 }
            SettingRow { label: "Back to normal"; description: "A level ends when every sensor is this much below its number, so it doesn't flicker on and off"
                AlertNumberField { value: page.alerts.hysteresis; onEdited: v => page.alerts.hysteresis = Math.max(1, v) } }
            SettingRow { label: "Higher levels keep the lower ones"; description: "At Hot the fans stay at max too"
                Switch { checked: page.alerts.cumulative; onToggled: page.alerts.cumulative = !page.alerts.cumulative } }
            SettingRow { divider: false; label: "Fix wrong readings"; description: "If the Corsair hub reports something impossible (liquid over 100 °C), restart OpenLinkHub instead of reacting to it"
                Switch { checked: page.alerts.fixReadings; onToggled: page.alerts.fixReadings = !page.alerts.fixReadings } }
        }
    }
    readonly property var defaultLevels: [
        { name: "Warm", cpu: 90, gpu: 83, liquid: 45, hold: 30, actions: ["fans"] },
        { name: "Hot", cpu: 96, gpu: 88, liquid: 52, hold: 30, actions: ["lights", "notify", "log"] },
        { name: "Critical", cpu: 98, gpu: 92, liquid: 57, hold: 10, actions: ["log", "notifySound"] },
        { name: "Emergency", cpu: 105, gpu: 97, liquid: 62, hold: 5, actions: ["shutdown"] }
    ]

    // ---------- setup ----------
    Section {
        id: setupSec
        icon: "build"; title: "Setup"; subtitle: "What the page needs · fixes open a terminal so you see what runs"
        // Todo bien: una línea de resumen y los detalles plegados. Si falta algo, se ven todas las filas
        readonly property var olh: page.st?.olh ?? null
        readonly property bool allOk: !!page.st && page.st.openrgb.installed && !!olh?.installed && page.st.polkit && page.st.i2c.access && !!page.board
        readonly property bool showRows: !allOk || page.setupOpen
        SetupRow {
            id: setupSummary
            visible: setupSec.allOk
            divider: false; icon: "task_alt"; state_: "ok"; label: "Everything is ready"
            description: `OpenRGB, OpenLinkHub ${page.st?.olh?.active ? "running" : "stopped"}, permissions, ${page.board ? 1 : 0} board and ${page.rams.length} RAM found`
            action: page.setupOpen ? "Hide details" : "Details"; actionIcon: page.setupOpen ? "expand_less" : "expand_more"
            onActed: page.setupOpen = !page.setupOpen
        }
        Column {
            visible: setupSec.showRows
            width: parent.width
            readonly property var olh: setupSec.olh
            SetupRow {
                divider: setupSummary.visible; icon: "memory"; label: "OpenRGB"
                description: "Motherboard (ASUS Aura) and memory · applies the colors and exits, nothing stays running"
                state_: !page.st ? "" : page.st.openrgb.installed ? "ok" : "warn"; status: page.st ? (page.st.openrgb.installed ? "Installed" : "Missing") : ""
                action: page.st && !page.st.openrgb.installed ? "Install" : ""
                onActed: page.inTerminal("sudo pacman -S --needed openrgb")
            }
            SetupRow {
                icon: "mode_fan"; label: "OpenLinkHub"
                description: "Corsair iCUE LINK hub, fans, pump and screen · stops when Lights is off"
                readonly property var olh: parent.olh
                state_: !olh ? "" : !olh.installed ? "warn" : olh.active ? "ok" : "off"
                status: !olh ? "" : !olh.installed ? "Missing" : olh.active ? `Running · ${page.mb(olh.memory)} MB RAM · ${olh.cpu < 0.1 ? "<0.1" : olh.cpu.toFixed(1)}% of the CPU` : "Stopped"
                action: olh && !olh.installed ? "Install" : ""
                onActed: page.inTerminal("if command -v paru >/dev/null; then paru -S --needed openlinkhub-bin; else yay -S --needed openlinkhub-bin; fi")
            }
            SetupRow {
                icon: "key"; label: "No password for the switch"
                description: "Lets Lights start and stop OpenLinkHub (polkit rule, only that service)"
                state_: !page.st ? "" : page.st.polkit ? "ok" : "warn"; status: page.st ? (page.st.polkit ? "Set up" : "Missing") : ""
                action: page.st && !page.st.polkit ? "Fix" : ""
                onActed: page.inTerminal('sudo install -Dm644 "$(readlink -f "$1")/../packages/polkit/50-shell-lighting.rules" /etc/polkit-1/rules.d/50-shell-lighting.rules && echo Done')
            }
            SetupRow {
                icon: "sd_card"; label: "Memory access"
                description: "The RAM lights are on the SMBus: i2c-dev loaded at boot and access to /dev/i2c-*"
                state_: !page.st ? "" : page.st.i2c.access ? "ok" : "warn"; status: page.st ? (page.st.i2c.access ? "Set up" : "Missing") : ""
                action: page.st && !page.st.i2c.access ? "Fix" : ""
                onActed: page.inTerminal('sudo install -Dm644 "$(readlink -f "$1")/../packages/modules-load/i2c-dev.conf" /etc/modules-load.d/i2c-dev.conf && sudo modprobe i2c-dev && echo Done')
            }
            SetupRow {
                icon: "search"; label: "Board and memory"
                description: "OpenRGB looks for them once and remembers; look again after changing hardware"
                state_: !page.st?.openrgb?.installed ? "" : page.board ? "ok" : "warn"
                status: page.st?.openrgb?.installed ? `${page.board ? 1 : 0} board · ${page.rams.length} RAM` : ""
                action: page.st?.openrgb?.installed ? "Detect again" : ""; actionIcon: "refresh"
                onActed: Lighting.rescan()
            }
        }
    }
}
