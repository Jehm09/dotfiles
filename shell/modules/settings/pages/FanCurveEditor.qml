pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Curva propia de ventiladores y bomba (Lighting → Devices → Custom, mockup 30) sobre la temperatura del líquido.
// Se arrastran los puntos; doble clic agrega uno a la serie elegida y clic derecho lo quita. Desde 55 °C todo va
// al 100 % y la bomba no baja de 50 % (lo impone lighting.py; acá se ve igual). Con preset (Quiet/Balanced/
// Performance) solo muestra esa curva, sin editar; Quiet y Performance son de OpenLinkHub y miden la CPU.
Rectangle {
    id: root
    width: parent?.width ?? 0
    implicitHeight: col.implicitHeight + Theme.s(24)
    radius: Theme.radiusControl
    color: Theme.layer2

    property string preset: ""
    readonly property bool editing: preset === ""
    readonly property var presetCurve: Lighting.curves?.presets?.[preset] ?? null
    readonly property bool cpu: !editing && presetCurve?.sensor === "CPU"
    readonly property real minX: 20
    readonly property real maxX: cpu ? 100 : 60
    readonly property real step: cpu ? 10 : 5
    readonly property real fullAt: Lighting.curves?.fullAt ?? 55
    readonly property real pumpMin: Lighting.curves?.pumpMin ?? 50
    readonly property var series: ({ fans: { label: "Fans", tone: Theme.primary }, pump: { label: "Pump", tone: Theme.tertiary } })

    // Puntos editables (los de antes de fullAt); los de fullAt en adelante son fijos
    property var fans: []
    property var pump: []
    property string active: "fans"
    property var snapshot: null       // la curva al abrir, para Reset

    function editable(points) { return Array.from(points ?? []).filter(p => p[0] < fullAt).map(p => [p[0], p[1]]); }
    function balanced() { return Lighting.curves?.Balanced ?? null; }
    function load() {
        const c = Lighting.cfg.customCurve ?? {}, b = balanced();
        const src = c.fans?.length ? c : b;
        if (!src) return;
        fans = editable(src.fans);
        pump = editable(src.pump).map(p => [p[0], Math.max(pumpMin, p[1])]);
        if (!snapshot) snapshot = { fans: fans, pump: pump };
    }
    Component.onCompleted: { load(); Resources.tempWatchers++; if (!editing && !presetCurve) Lighting.loadCurves(); }
    Component.onDestruction: Resources.tempWatchers--
    onEditingChanged: if (editing) load()
    onPresetChanged: if (!editing && !presetCurve) Lighting.loadCurves()
    Connections { target: Lighting; function onCurvesChanged() { if (!root.fans.length) root.load(); } }

    function commit() { Lighting.setCustomCurve({ fans: fans, pump: pump }); }
    function full(points) { return points.concat([[fullAt, 100], [maxX, 100]]); }
    // Lo que se dibuja de una serie: la propia con la zona fija, o la del preset
    function line(k) { return editing ? full(root[k]) : Array.from(presetCurve?.[k] ?? []).map(p => [p[0], p[1]]); }
    // % de la serie a una temperatura (interpolación lineal, como se dibuja)
    function at(k, t) {
        const p = line(k);
        if (!p.length) return 0;
        if (t <= p[0][0]) return p[0][1];
        for (let i = 1; i < p.length; i++)
            if (t <= p[i][0]) return p[i - 1][1] + (p[i][1] - p[i - 1][1]) * (t - p[i - 1][0]) / (p[i][0] - p[i - 1][0]);
        return 100;
    }

    readonly property var pumpMember: Lighting.members.find(m => m.pump) ?? null
    readonly property var fanMembers: Lighting.members.filter(m => !m.pump && m.rpm > 0)
    readonly property real liquid: pumpMember?.temperature ?? 0
    readonly property real now: cpu ? (Resources.cpuTemp || 0) : liquid
    function fmt(n) { return Math.round(n).toLocaleString(Qt.locale("en_US"), "f", 0).replace(/,/g, " "); }

    Column {
        id: col
        x: Theme.s(12); y: Theme.s(12)
        width: parent.width - Theme.s(24)
        spacing: Theme.s(8)

        // Leyenda (editando, elige la serie a la que se agregan puntos) y ayuda
        Item {
            width: parent.width; height: Theme.s(24)
            Row {
                spacing: Theme.s(6)
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: ["fans", "pump"]
                    Rectangle {
                        id: chip
                        required property string modelData
                        readonly property var s: root.series[modelData]
                        readonly property bool on: root.active === modelData
                        width: chipRow.implicitWidth + Theme.s(16); height: Theme.s(24); radius: height / 2
                        color: on ? Qt.rgba(s.tone.r, s.tone.g, s.tone.b, 0.16) : "transparent"
                        border.width: 1; border.color: on ? Qt.rgba(s.tone.r, s.tone.g, s.tone.b, 0.5) : Theme.line
                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: Theme.s(6)
                            Rectangle { width: Theme.s(12); height: Theme.s(3); radius: height / 2; color: chip.s.tone; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: chip.s.label; color: chip.on ? Theme.textHi : Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { anchors.fill: parent; enabled: root.editing; cursorShape: Qt.PointingHandCursor; onClicked: root.active = chip.modelData }
                    }
                }
            }
            Label {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                text: root.editing ? "Drag a point · double-click to add · right-click to remove"
                    : root.cpu ? "OpenLinkHub's profile · follows the CPU temperature" : "Follows the liquid temperature, like iCUE's Balanced"
                color: Theme.textDim; font.pixelSize: Theme.s(11.5)
            }
        }

        // ---- gráfico ----
        Item {
            id: chart
            width: parent.width
            height: Theme.s(250)
            readonly property real padL: Theme.s(40)
            readonly property real padB: Theme.s(22)
            readonly property real padT: Theme.s(8)
            readonly property real plotW: width - padL - Theme.s(10)
            readonly property real plotH: height - padB - padT
            function px(t) { return padL + (t - root.minX) / (root.maxX - root.minX) * plotW; }
            function py(v) { return padT + (1 - v / 100) * plotH; }
            function toT(x) { return root.minX + (x - padL) / plotW * (root.maxX - root.minX); }
            function toV(y) { return (1 - (y - padT) / plotH) * 100; }

            Canvas {
                id: canvas
                anchors.fill: parent
                property var deps: [root.fans, root.pump, root.active, root.now, root.presetCurve, root.editing, Theme.primary, Theme.tertiary]
                onDepsChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const L = chart.padL, T = chart.padT, W = chart.plotW, H = chart.plotH;
                    // zona fija (≥ fullAt)
                    if (root.editing) {
                        g.fillStyle = Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04);
                        g.fillRect(chart.px(root.fullAt), T, chart.px(root.maxX) - chart.px(root.fullAt), H);
                    }
                    g.strokeStyle = Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07);
                    g.lineWidth = 1;
                    for (let t = root.minX; t <= root.maxX; t += root.step) { g.beginPath(); g.moveTo(chart.px(t), T); g.lineTo(chart.px(t), T + H); g.stroke(); }
                    for (let v = 0; v <= 100; v += 25) { g.beginPath(); g.moveTo(L, chart.py(v)); g.lineTo(L + W, chart.py(v)); g.stroke(); }
                    // mínimo de la bomba
                    if (root.editing) {
                        g.setLineDash([3, 4]);
                        g.strokeStyle = Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.25);
                        g.beginPath(); g.moveTo(L, chart.py(root.pumpMin)); g.lineTo(L + W, chart.py(root.pumpMin)); g.stroke();
                        g.setLineDash([]);
                    }
                    // Las de OpenLinkHub siguen hasta 200 °C: se recortan al gráfico
                    g.save();
                    g.beginPath(); g.rect(L, 0, W, chart.height); g.clip();
                    for (const k of root.active === "fans" ? ["pump", "fans"] : ["fans", "pump"]) {
                        const pts = root.line(k);
                        g.strokeStyle = root.series[k].tone;
                        g.globalAlpha = k === root.active ? 1 : 0.55;
                        g.lineWidth = Theme.s(2);
                        g.beginPath();
                        pts.forEach((p, i) => i ? g.lineTo(chart.px(p[0]), chart.py(p[1])) : g.moveTo(chart.px(p[0]), chart.py(p[1])));
                        g.stroke();
                    }
                    g.restore();
                    g.globalAlpha = 1;
                    // ahora
                    if (root.now >= root.minX && root.now <= root.maxX) {
                        g.setLineDash([3, 3]);
                        g.strokeStyle = Theme.warn;
                        g.lineWidth = 1;
                        g.beginPath(); g.moveTo(chart.px(root.now), T); g.lineTo(chart.px(root.now), T + H); g.stroke();
                        g.setLineDash([]);
                    }
                }
            }
            // Ejes
            Repeater {
                model: [0, 25, 50, 75, 100]
                Label {
                    required property int modelData
                    x: 0; width: chart.padL - Theme.s(6); y: chart.py(modelData) - height / 2
                    horizontalAlignment: Text.AlignRight
                    text: modelData + "%"; color: Theme.textDim; font.pixelSize: Theme.s(10.5)
                }
            }
            Repeater {
                model: Math.round((root.maxX - root.minX) / root.step) + 1
                Label {
                    required property int index
                    readonly property int t: root.minX + index * root.step
                    x: chart.px(t) - width / 2; y: chart.height - height
                    text: t + "°"; color: Theme.textDim; font.pixelSize: Theme.s(10.5)
                }
            }
            Label {
                visible: root.now >= root.minX && root.now <= root.maxX
                x: chart.px(root.now) + Theme.s(5); y: chart.padT
                text: `now ${Math.round(root.now)}°`; color: Theme.warn; font.pixelSize: Theme.s(11)
            }
            Label {
                visible: root.editing
                x: chart.px(root.fullAt) + Theme.s(6); y: chart.py(100) + Theme.s(6)
                width: chart.px(root.maxX) - chart.px(root.fullAt) - Theme.s(10)
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: "Always 100 %"; color: Theme.textDim; font.pixelSize: Theme.s(10.5)
            }

            // Doble clic en el fondo: agrega un punto a la serie elegida
            MouseArea {
                anchors.fill: parent
                enabled: root.editing
                acceptedButtons: Qt.LeftButton
                onDoubleClicked: m => {
                    const t = Math.round(chart.toT(m.x)), v = Math.round(chart.toV(m.y));
                    if (t <= root.minX || t >= root.fullAt) return;
                    const pts = root[root.active].slice();
                    if (pts.some(p => p[0] === t)) return;
                    pts.push([t, Math.max(root.active === "pump" ? root.pumpMin : 0, Math.min(100, v))]);
                    pts.sort((a, b) => a[0] - b[0]);
                    root[root.active] = pts;
                    root.commit();
                }
            }

            // Puntos
            Repeater {
                model: ["pump", "fans"]
                Item {
                    id: ser
                    required property string modelData
                    anchors.fill: parent
                    visible: root.editing
                    z: root.active === modelData ? 2 : 1
                    Repeater {
                        model: root[ser.modelData].length
                        Rectangle {
                            id: dot
                            required property int index
                            readonly property var p: root[ser.modelData][index] ?? [0, 0]
                            readonly property bool hot: dotMa.containsMouse || dotMa.pressed
                            objectName: `dot-${ser.modelData}-${index}`
                            width: Theme.s(hot ? 14 : 11); height: width; radius: width / 2
                            x: chart.px(p[0]) - width / 2; y: chart.py(p[1]) - height / 2
                            color: root.series[ser.modelData].tone
                            border.width: Theme.s(2); border.color: Theme.layer2
                            MouseArea {
                                id: dotMa
                                anchors.fill: parent; anchors.margins: -Theme.s(6)
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                preventStealing: true
                                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                onPressed: m => { if (m.button === Qt.LeftButton) root.active = ser.modelData; }
                                onClicked: m => {
                                    if (m.button !== Qt.RightButton) return;
                                    const pts = root[ser.modelData];
                                    if (pts.length <= 2) return;
                                    root[ser.modelData] = pts.filter((_, i) => i !== dot.index);
                                    root.commit();
                                }
                                onPositionChanged: m => {
                                    if (!pressed || !(pressedButtons & Qt.LeftButton)) return;
                                    const c = mapToItem(chart, m.x, m.y), pts = root[ser.modelData].slice(), i = dot.index;
                                    const lo = i > 0 ? pts[i - 1][0] + 1 : root.minX, hi = i < pts.length - 1 ? pts[i + 1][0] - 1 : root.fullAt - 1;
                                    const t = Math.max(lo, Math.min(hi, Math.round(chart.toT(c.x))));
                                    const v = Math.max(ser.modelData === "pump" ? root.pumpMin : 0, Math.min(100, Math.round(chart.toV(c.y))));
                                    pts[i] = [t, v];
                                    root[ser.modelData] = pts;
                                }
                                onReleased: m => { if (m.button === Qt.LeftButton) root.commit(); }
                            }
                            ToolTipLabel { text: `${dot.p[0]} °C → ${dot.p[1]} %`; shown: dot.hot }
                        }
                    }
                }
            }
        }

        // ---- ahora y acciones ----
        Item {
            width: parent.width; height: Theme.s(32)
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.pumpMember !== null && (!root.cpu || root.now > 0)
                textFormat: Text.StyledText
                text: `Now: ${root.cpu ? "CPU" : "liquid"} <b>${Math.round(root.now)} °C</b> → fans <b>${Math.round(root.at("fans", root.now))} %</b>`
                    + (root.fanMembers.length ? ` (${root.fmt(root.fanMembers.reduce((a, m) => a + m.rpm, 0) / root.fanMembers.length)} rpm)` : "")
                    + ` · pump <b>${Math.round(root.at("pump", root.now))} %</b> (${root.fmt(root.pumpMember?.rpm ?? 0)} rpm)`
                color: Theme.textDim; font.pixelSize: Theme.s(12)
            }
            Row {
                visible: root.editing
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(8)
                ActionButton { icon: "content_copy"; text: "Start from Balanced"; enabled: root.balanced() !== null
                    onClicked: { const b = root.balanced(); root.fans = root.editable(b.fans); root.pump = root.editable(b.pump); root.commit(); } }
                ActionButton { icon: "restart_alt"; text: "Reset"
                    enabled: root.snapshot !== null; onClicked: { root.fans = root.snapshot.fans; root.pump = root.snapshot.pump; root.commit(); } }
            }
        }
    }
}
