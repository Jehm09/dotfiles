pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets
import "lightingfx.js" as Fx

// Settings → Lighting → Layout (mockup 16): dónde va cada ventilador de la cadena LINK. Cada lugar del dibujo
// dice su nombre corto (T1 = arriba 1…) y qué ventilador tiene; "Find my fans" prende uno a la vez en blanco y
// se hace clic donde está. Pasar el mouse por una fila resalta su lugar, y al revés.
Item {
    id: root
    readonly property var cfg: Config.options.lighting
    readonly property var layout: cfg.layout
    readonly property var fans: Lighting.members.filter(m => !m.pump)
    readonly property var pump: Lighting.members.find(m => m.pump) ?? null
    property string hover: ""              // lugar ("top-1") o ventilador ("SERIAL:canal") bajo el mouse
    property int finding: -1               // índice en fans mientras se buscan
    property bool moreSides: false
    readonly property var current: finding >= 0 ? fans[finding] ?? null : null
    implicitHeight: Math.max(drawCol.implicitHeight, listCol.implicitHeight)

    function key(m) { return m.serial + ":" + m.channel; }
    function slotOf(m) { return layout.slots?.[key(m)] ?? ""; }
    function ownerOf(slot) { return Lighting.members.find(m => slotOf(m) === slot) ?? null; }
    function numberOf(m) { return Lighting.members.indexOf(m) + 1; }
    function setLayout(changes) { cfg.layout = Object.assign({}, cfg.layout, changes); }
    function place(m, slot) {
        const slots = Object.assign({}, layout.slots ?? {});
        for (const k in slots) if (slots[k] === slot) delete slots[k];      // un lugar, un ventilador
        slots[key(m)] = slot;
        setLayout({ slots });
    }
    function startFind() { finding = 0; if (current) Lighting.find(current.serial, current.channel); }
    function next() {
        finding++;
        if (finding >= fans.length) endFind();
        else Lighting.find(current.serial, current.channel);
    }
    function endFind() { finding = -1; Lighting.endFind(); }
    Component.onDestruction: if (finding >= 0) Lighting.endFind()

    // Lugares en coordenadas del dibujo (420 × 396), frente a la derecha
    readonly property var slots: {
        const out = [], L = layout;
        for (let i = 0; i < Math.min(3, L.top ?? 0); i++) out.push({ id: `top-${i + 1}`, tag: `T${i + 1}`, x: 300 - i * 86, y: 60, r: 32 });
        for (let i = 0; i < Math.min(3, L.front ?? 0); i++) out.push({ id: `front-${i + 1}`, tag: `F${i + 1}`, x: 362, y: 150 + i * 78, r: 32 });
        for (let i = 0; i < Math.min(1, L.rear ?? 0); i++) out.push({ id: "rear-1", tag: "R1", x: 50, y: 150, r: 30 });
        for (let i = 0; i < Math.min(3, L.bottom ?? 0); i++) out.push({ id: `bottom-${i + 1}`, tag: `B${i + 1}`, x: 290 - i * 70, y: 350, r: 24 });
        return out;
    }

    // ---------- el dibujo ----------
    Column {
        id: drawCol
        width: Theme.s(400); spacing: Theme.s(12)
        Rectangle {
            id: box
            readonly property real k: width / 420
            width: parent.width; height: width * 396 / 420
            radius: Theme.radiusCard; color: Theme.layer2
            Rectangle { x: 12 * box.k; y: 12 * box.k; width: 396 * box.k; height: 372 * box.k; radius: 10 * box.k; color: Theme.layer1; border.width: 1; border.color: Theme.line }
            Rectangle { x: 86 * box.k; y: 106 * box.k; width: 214 * box.k; height: 196 * box.k; radius: 6 * box.k; color: Qt.darker(Theme.layer2, 1.1); border.width: 1; border.color: Theme.line }
            Label { x: 396 * box.k - width; y: 22 * box.k; visible: (root.layout.top ?? 0) > 0; text: "TOP"; color: Theme.outline; font.pixelSize: Theme.s(10); font.letterSpacing: 1 }
            Label { x: 396 * box.k - width; y: 100 * box.k; visible: (root.layout.front ?? 0) > 0; text: "FRONT"; color: Theme.outline; font.pixelSize: Theme.s(10); font.letterSpacing: 1 }
            Label { x: 24 * box.k; y: 188 * box.k; visible: (root.layout.rear ?? 0) > 0; text: "REAR"; color: Theme.outline; font.pixelSize: Theme.s(10); font.letterSpacing: 1 }
            Label { x: 24 * box.k; y: 372 * box.k - height; visible: (root.layout.side ?? 0) > 0; text: `+ ${root.layout.side} ON THE SIDE PANEL`; color: Theme.outline; font.pixelSize: Theme.s(10) }

            // La bomba
            Rectangle {
                x: (193 - 34) * box.k; y: (204 - 34) * box.k; width: 68 * box.k; height: width; radius: width / 2
                color: "transparent"; border.width: Theme.s(3); border.color: root.pump && root.hover === root.key(root.pump) ? Theme.primary : Theme.layer4
                Column {
                    anchors.centerIn: parent
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Pump"; color: Theme.textHi; font.weight: Font.DemiBold; font.pixelSize: Theme.s(13) }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; visible: !!root.pump; text: root.pump ? `#${root.numberOf(root.pump)}` : ""; color: Theme.textDim; font.pixelSize: Theme.s(10.5) }
                }
            }
            Repeater {
                model: root.slots
                Rectangle {
                    id: slotItem
                    required property var modelData
                    readonly property var owner: root.ownerOf(modelData.id)
                    readonly property bool lit: root.hover === modelData.id || (!!owner && root.hover === root.key(owner))
                    x: (modelData.x - modelData.r) * box.k; y: (modelData.y - modelData.r) * box.k
                    width: modelData.r * 2 * box.k; height: width; radius: width / 2
                    color: slotTap.hovered && root.current ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.12) : "transparent"
                    border.width: Theme.s(owner ? 4 : 2)
                    border.color: lit ? Theme.primary : owner ? Theme.layer4 : Theme.outline
                    scale: lit ? 1.08 : 1
                    Behavior on scale { Anim { duration: 200 } }
                    Behavior on border.color { ColorAnimation { duration: 200 } }
                    // Mientras se buscan: todos los lugares se ofrecen
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -Theme.s(4); radius: width / 2
                        color: "transparent"; border.width: Theme.s(3); border.color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                        visible: !!root.current
                    }
                    Column {
                        anchors.centerIn: parent
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: slotItem.modelData.tag; color: slotItem.owner ? Theme.textHi : Theme.textDim; font.weight: Font.DemiBold; font.pixelSize: Theme.s(13) }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: slotItem.owner ? `#${root.numberOf(slotItem.owner)}` : "empty"; color: Theme.textDim; font.pixelSize: Theme.s(10) }
                    }
                    HoverHandler { id: slotTap; cursorShape: root.current ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onHoveredChanged: root.hover = hovered ? slotItem.modelData.id : (root.hover === slotItem.modelData.id ? "" : root.hover) }
                    TapHandler { onTapped: if (root.current) { root.place(root.current, slotItem.modelData.id); root.next(); } }
                }
            }
        }
        // Cuántos ventiladores tiene cada lado (se toca una vez)
        Flow {
            width: parent.width; spacing: Theme.s(12)
            Label { height: Theme.s(30); verticalAlignment: Text.AlignVCenter; text: "Fans per side"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
            Repeater {
                model: Fx.SIDES.filter(s => ["top", "front", "rear"].includes(s[0]) || root.moreSides || (root.layout[s[0]] ?? 0) > 0)
                Row {
                    id: sideRow
                    required property var modelData
                    spacing: Theme.s(6)
                    Label { anchors.verticalCenter: parent.verticalCenter; text: sideRow.modelData[1]; color: Theme.text; font.pixelSize: Theme.s(12) }
                    Segmented {
                        anchors.verticalCenter: parent.verticalCenter
                        options: Array.from({ length: sideRow.modelData[2] + 1 }, (_, i) => ({ value: i, label: String(i) }))
                        value: root.layout[sideRow.modelData[0]] ?? 0
                        onPicked: v => { const ch = {}; ch[sideRow.modelData[0]] = v; root.setLayout(ch); }
                    }
                }
            }
            BarButton {
                visible: !root.moreSides && !(root.layout.bottom > 0) && !(root.layout.side > 0)
                implicitHeight: Theme.s(30); padding: Theme.s(10); baseColor: Theme.layer2
                tooltip: "Bottom and side panel"
                onClicked: root.moreSides = true
                Icon { text: "add"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                Label { text: "More sides"; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    // ---------- la cadena ----------
    Column {
        id: listCol
        anchors { left: drawCol.right; leftMargin: Theme.s(22); right: parent.right; top: parent.top }
        spacing: Theme.s(10)
        Rectangle {
            visible: root.fans.length > 0
            width: parent.width; height: guideRow.implicitHeight + Theme.s(24); radius: Theme.radiusControl
            color: Theme.primaryContainer
            Row {
                id: guideRow
                x: Theme.s(14); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(12)
                width: parent.width - Theme.s(28)
                Icon { anchors.verticalCenter: parent.verticalCenter; text: root.current ? "touch_app" : "auto_fix_high"; size: Theme.s(22); color: Theme.textOnPrimaryContainer }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Theme.s(34) - guideButtons.width - Theme.s(12)
                    Label { width: parent.width; text: root.current ? `Fan #${root.numberOf(root.current)} is blinking white` : "Not sure which is which?"; color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold }
                    Label { width: parent.width; text: root.current ? `Click where you see it in the picture (${root.finding + 1} of ${root.fans.length})` : "Each fan lights up in turn; click where it is"
                        color: Theme.textOnPrimaryContainer; opacity: 0.85; font.pixelSize: Theme.s(12) }
                }
                Row {
                    id: guideButtons
                    anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(8)
                    ActionButton { visible: !root.current; primary: true; icon: "search"; text: "Find my fans"; enabled: Lighting.cfg.enabled; onClicked: root.startFind() }
                    ActionButton { visible: !!root.current; text: "Skip"; onClicked: root.next() }
                    ActionButton { visible: !!root.current; text: "Done"; onClicked: root.endFind() }
                }
            }
        }
        Label {
            visible: Lighting.members.length === 0
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            text: Lighting.status?.olh?.active ? "OpenLinkHub doesn't see a LINK hub." : "Turn Lights on (with OpenLinkHub installed) to see the fans on the chain."
            color: Theme.textDim
        }
        Column {
            width: parent.width
            Repeater {
                model: Lighting.members
                Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property string at: modelData.pump ? "pump" : root.slotOf(modelData)
                    readonly property bool lit: root.hover === root.key(modelData) || (at !== "" && root.hover === at)
                    readonly property bool cur: !!root.current && root.key(root.current) === root.key(modelData)
                    width: parent.width; height: Theme.s(46); radius: Theme.s(6)
                    color: cur ? Theme.primaryContainer : lit ? Theme.layer2 : "transparent"
                    Behavior on color { ColorAnimation { duration: 150 } }
                    Rectangle { visible: row.index > 0; width: parent.width; height: 1; color: Theme.line }
                    HoverHandler { onHoveredChanged: root.hover = hovered ? root.key(row.modelData) : (root.hover === root.key(row.modelData) ? "" : root.hover) }
                    // Clic en un ventilador: ubicar solo ese (parpadea y se hace clic en el dibujo)
                    TapHandler { enabled: !row.modelData.pump && Lighting.cfg.enabled
                        onTapped: { root.finding = root.fans.findIndex(m => root.key(m) === root.key(row.modelData)); Lighting.find(row.modelData.serial, row.modelData.channel); } }
                    Row {
                        x: Theme.s(6); anchors.verticalCenter: parent.verticalCenter; spacing: Theme.s(10)
                        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: Theme.s(24); height: width; radius: width / 2; color: Theme.layer3
                            Label { anchors.centerIn: parent; text: String(row.index + 1); color: Theme.textHi; font.pixelSize: Theme.s(11.5); font.weight: Font.DemiBold } }
                        Icon { anchors.verticalCenter: parent.verticalCenter; text: row.modelData.pump ? "water_drop" : "mode_fan"; size: Theme.s(18); color: Theme.textDim }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: row.modelData.name; color: Theme.textHi }
                    }
                    Row {
                        anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(6)
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            height: Theme.s(26); width: whereRow.implicitWidth + Theme.s(20); radius: height / 2
                            color: row.at ? Theme.layer3 : Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.1)
                            Row {
                                id: whereRow
                                anchors.centerIn: parent; spacing: Theme.s(5)
                                Icon { text: row.at ? "location_on" : "help"; size: Theme.s(15); color: row.at ? Theme.textDim : Theme.warn; anchors.verticalCenter: parent.verticalCenter }
                                Label { text: Fx.slotName(row.at); color: row.at ? Theme.text : Theme.warn; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                            }
                        }
                        BarButton {
                            anchors.verticalCenter: parent.verticalCenter; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
                            tooltip: "Identify: makes this one blink for a moment"
                            onClicked: Lighting.identify(row.modelData.serial, row.modelData.channel)
                            Icon { text: "flare"; size: Theme.s(16) }
                        }
                    }
                }
            }
        }
    }
}
