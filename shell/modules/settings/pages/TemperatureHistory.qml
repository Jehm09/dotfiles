pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Historial de temperaturas (Temperature alerts, mockup 31): CPU, GPU y líquido de la última hora a 7 días, con la
// línea de Warm y las franjas de los niveles que se activaron. Lo guarda Thermal (máximo de cada minuto).
Rectangle {
    id: root
    property var levelColors: []
    width: parent?.width ?? 0
    implicitHeight: col.implicitHeight + Theme.s(24)
    radius: Theme.radiusControl
    color: Theme.layer2

    readonly property var keys: ["cpu", "gpu", "liquid"]
    readonly property var names: ({ cpu: "CPU", gpu: "GPU", liquid: "Liquid" })
    readonly property var tones: ({ cpu: Theme.primary, gpu: Theme.secondary, liquid: Theme.tertiary })
    readonly property var ranges: [{ value: 60, label: "1 h" }, { value: 360, label: "6 h" }, { value: 1440, label: "24 h" }, { value: 10080, label: "7 days" }]
    property int span: 360
    property var hidden: ({})
    property var rows: []           // [{ m, v: [cpu, gpu, liquid], lv }]
    property real nowMin: Math.floor(Date.now() / 60000)

    FileView {
        id: file
        path: Thermal.historyPath
        printErrors: false
        onLoaded: {
            root.nowMin = Math.floor(Date.now() / 60000);
            root.rows = text().trim().split("\n").filter(l => l).map(l => {
                const f = l.split(",");
                return { m: Number(f[0]), v: [f[1], f[2], f[3]].map(x => x === "" ? NaN : Number(x)), lv: Number(f[4] ?? -1) };
            });
        }
    }
    Connections { target: Thermal; function onHistoryWritten() { file.reload(); } }

    // Bins del rango (máximo de cada uno), para que 7 días entren en el ancho
    readonly property int binCount: Math.min(span, 240)
    readonly property var bins: {
        const start = nowMin - span, per = span / binCount, out = [];
        for (let i = 0; i < binCount; i++) out.push({ v: [NaN, NaN, NaN], lv: -1, m: Math.round(start + (i + 1) * per) });
        for (const r of rows) {
            if (r.m <= start || r.m > nowMin) continue;
            const b = out[Math.min(binCount - 1, Math.floor((r.m - start - 1) / per))];
            r.v.forEach((x, k) => { if (!isNaN(x)) b.v[k] = isNaN(b.v[k]) ? x : Math.max(b.v[k], x); });
            b.lv = Math.max(b.lv, r.lv);
            b.m = isNaN(b.v[0]) && isNaN(b.v[1]) && isNaN(b.v[2]) ? b.m : r.m;
        }
        return out;
    }
    readonly property var shown: keys.filter(k => !hidden[k])
    readonly property var extent: {
        let lo = Infinity, hi = -Infinity;
        for (const b of bins) shown.forEach(k => { const x = b.v[keys.indexOf(k)]; if (!isNaN(x)) { lo = Math.min(lo, x); hi = Math.max(hi, x); } });
        if (warmValue > 0) hi = Math.max(hi, warmValue);
        if (lo === Infinity) return [20, 100];
        lo = Math.floor((lo - 5) / 10) * 10; hi = Math.ceil((hi + 5) / 10) * 10;
        return [lo, Math.max(hi, lo + 40)];
    }
    // La línea de Warm (primer nivel) del sensor que esté solo en pantalla, o de la CPU
    readonly property string warmKey: shown.length === 1 ? shown[0] : "cpu"
    readonly property real warmValue: Thermal.levels[0]?.[warmKey] ?? 0
    readonly property bool hasData: bins.some(b => b.v.some(x => !isNaN(x)))

    // Tramos seguidos con un nivel activo: { from, to (bins), lv, m0, m1 }
    readonly property var bands: {
        const out = [];
        bins.forEach((b, i) => {
            const last = out[out.length - 1];
            if (b.lv < 0) return;
            if (last && last.to === i - 1 && last.lv === b.lv) { last.to = i; last.m1 = b.m; }
            else out.push({ from: i, to: i, lv: b.lv, m0: b.m, m1: b.m });
        });
        return out;
    }
    function timeOf(m) { const d = new Date(m * 60000); return span > 1440 ? Qt.locale("en_US").toString(d, "ddd HH:mm") : Qt.formatTime(d, "HH:mm"); }
    readonly property var peaks: keys.map((k, i) => {
        let best = null;
        for (const r of rows) if (r.m > nowMin - span && !isNaN(r.v[i]) && (!best || r.v[i] > best.v)) best = { v: r.v[i], m: r.m };
        return best;
    })
    // Veces que empezó cada nivel en el rango y cuánto duró en total
    readonly property string levelsText: {
        const n = {}, mins = {};
        let prev = -1;
        for (const r of rows) {
            if (r.m <= nowMin - span) continue;
            if (r.lv >= 0) { mins[r.lv] = (mins[r.lv] ?? 0) + 1; if (r.lv > prev) n[r.lv] = (n[r.lv] ?? 0) + 1; }
            prev = r.lv;
        }
        const times = c => c === 1 ? "once" : c === 2 ? "twice" : `${c} times`;
        const parts = Object.keys(n).sort().map(i => `${Thermal.levels[i]?.name ?? "Level " + (Number(i) + 1)} ${times(n[i])} (${mins[i]} min)`);
        return parts.join(" · ");
    }

    Column {
        id: col
        x: Theme.s(12); y: Theme.s(12)
        width: parent.width - Theme.s(24)
        spacing: Theme.s(8)

        Item {
            width: parent.width; height: Theme.s(30)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.s(14)
                Repeater {
                    model: root.keys
                    Item {
                        id: leg
                        required property string modelData
                        readonly property bool off: !!root.hidden[modelData]
                        width: legRow.implicitWidth; height: Theme.s(24)
                        opacity: off ? 0.4 : 1
                        Row {
                            id: legRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.s(6)
                            Rectangle { width: Theme.s(12); height: Theme.s(3); radius: height / 2; color: root.tones[leg.modelData]; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: root.names[leg.modelData]; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const h = Object.assign({}, root.hidden);
                                if (h[leg.modelData]) delete h[leg.modelData]; else if (root.shown.length > 1) h[leg.modelData] = true;
                                root.hidden = h;
                            }
                        }
                    }
                }
                Row {
                    visible: root.warmValue > 0
                    spacing: Theme.s(6)
                    Rectangle { width: Theme.s(12); height: Theme.s(2); color: root.levelColors[0] ?? Theme.warn; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: `${Thermal.levels[0]?.name ?? "Warm"} line (${root.names[root.warmKey]} ${root.warmValue}°)`; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Segmented {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                options: root.ranges
                value: root.span
                onPicked: v => root.span = v
            }
        }

        Item {
            id: chart
            width: parent.width
            height: Theme.s(210)
            readonly property real padL: Theme.s(34)
            readonly property real padB: Theme.s(22)
            readonly property real padT: Theme.s(16)
            readonly property real plotW: width - padL - Theme.s(8)
            readonly property real plotH: height - padB - padT
            function px(i) { return padL + (i + 0.5) / root.binCount * plotW; }
            function py(v) { return padT + (1 - (v - root.extent[0]) / (root.extent[1] - root.extent[0])) * plotH; }

            Canvas {
                id: canvas
                anchors.fill: parent
                property var deps: [root.bins, root.hidden, root.extent, root.warmValue, Theme.primary]
                onDepsChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d");
                    g.reset();
                    const L = chart.padL, T = chart.padT, W = chart.plotW, H = chart.plotH, bw = W / root.binCount;
                    // franjas de niveles
                    root.bins.forEach((b, i) => {
                        if (b.lv < 0) return;
                        const c = Qt.color(root.levelColors[b.lv] ?? Theme.warn);
                        g.fillStyle = Qt.rgba(c.r, c.g, c.b, 0.14);
                        g.fillRect(L + i * bw, T, bw + 0.5, H);
                    });
                    g.strokeStyle = Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07);
                    g.lineWidth = 1;
                    for (let v = root.extent[0]; v <= root.extent[1]; v += 20) { g.beginPath(); g.moveTo(L, chart.py(v)); g.lineTo(L + W, chart.py(v)); g.stroke(); }
                    if (root.warmValue > 0) {
                        const c = Qt.color(root.levelColors[0] ?? Theme.warn);
                        g.setLineDash([4, 4]); g.strokeStyle = Qt.rgba(c.r, c.g, c.b, 0.6);
                        g.beginPath(); g.moveTo(L, chart.py(root.warmValue)); g.lineTo(L + W, chart.py(root.warmValue)); g.stroke();
                        g.setLineDash([]);
                    }
                    g.lineWidth = Theme.s(1.6);
                    g.lineJoin = "round";
                    root.keys.forEach((k, ki) => {
                        if (root.hidden[k]) return;
                        g.strokeStyle = root.tones[k];
                        g.beginPath();
                        let pen = false;
                        root.bins.forEach((b, i) => {
                            const v = b.v[ki];
                            if (isNaN(v)) { pen = false; return; }
                            pen ? g.lineTo(chart.px(i), chart.py(v)) : g.moveTo(chart.px(i), chart.py(v));
                            pen = true;
                        });
                        g.stroke();
                    });
                }
            }
            // Ejes
            Repeater {
                model: Math.floor((root.extent[1] - root.extent[0]) / 20) + 1
                Label {
                    required property int index
                    readonly property int v: root.extent[0] + index * 20
                    width: chart.padL - Theme.s(6); y: chart.py(v) - height / 2
                    horizontalAlignment: Text.AlignRight
                    text: v + "°"; color: Theme.textDim; font.pixelSize: Theme.s(10.5)
                }
            }
            Repeater {
                model: 6
                Label {
                    required property int index
                    readonly property real m: root.nowMin - root.span + index * root.span / 5
                    x: Math.max(0, Math.min(chart.width - width, chart.padL + index / 5 * chart.plotW - width / 2)); y: chart.height - height
                    text: root.timeOf(m); color: Theme.textDim; font.pixelSize: Theme.s(10.5)
                }
            }
            Repeater {
                model: root.bands
                Label {
                    required property var modelData
                    x: Math.min(chart.width - width, chart.padL + modelData.from / root.binCount * chart.plotW + Theme.s(3)); y: 0
                    text: `${Thermal.levels[modelData.lv]?.name ?? ""} ${root.timeOf(modelData.m0 - root.span / root.binCount)}–${root.timeOf(modelData.m1)}`
                    color: root.levelColors[modelData.lv] ?? Theme.warn; font.pixelSize: Theme.s(10.5)
                }
            }
            Label {
                anchors.centerIn: parent
                visible: !root.hasData
                text: Thermal.enabled ? "No history yet: it's saved every minute while the alerts are on" : "Turn the alerts on to start saving the history"
                color: Theme.textDim
            }

            // Valores del minuto bajo el mouse
            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                readonly property int bin: Math.floor((mouseX - chart.padL) / chart.plotW * root.binCount)
                readonly property var b: containsMouse && bin >= 0 && bin < root.binCount ? root.bins[bin] : null
                readonly property bool has: b !== null && b.v.some(x => !isNaN(x))
            }
            Rectangle {
                visible: hover.has
                x: chart.px(hover.bin); y: chart.padT; width: 1; height: chart.plotH
                color: Theme.textDim; opacity: 0.6
            }
            Rectangle {
                visible: hover.has
                readonly property real want: chart.px(hover.bin) + Theme.s(10)
                x: want + width > chart.width ? chart.px(hover.bin) - width - Theme.s(10) : want
                y: chart.padT
                width: tip.implicitWidth + Theme.s(16); height: tip.implicitHeight + Theme.s(10)
                radius: Theme.radiusSmall; color: Theme.layer4
                Label {
                    id: tip
                    anchors.centerIn: parent
                    textFormat: Text.StyledText
                    text: !hover.has ? "" : `${root.timeOf(hover.b.m)}  ` + root.keys.map((k, i) => isNaN(hover.b.v[i]) || root.hidden[k] ? ""
                        : `<font color="${root.tones[k]}">${root.names[k]}</font> ${Math.round(hover.b.v[i])}°`).filter(s => s).join("  ")
                        + (hover.b.lv >= 0 ? `  · ${Thermal.levels[hover.b.lv]?.name ?? ""}` : "")
                    color: Theme.textHi; font.pixelSize: Theme.s(11.5)
                }
            }
        }

        // Picos y niveles alcanzados
        Row {
            visible: root.hasData
            spacing: Theme.s(26)
            Repeater {
                model: root.keys
                Column {
                    id: peak
                    required property string modelData
                    required property int index
                    visible: root.peaks[index] !== null
                    Label { text: root.names[peak.modelData] + " peak"; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                    Label { text: root.peaks[peak.index] ? `${Math.round(root.peaks[peak.index].v)}° · ${root.timeOf(root.peaks[peak.index].m)}` : ""
                        color: Theme.textHi; font.pixelSize: Theme.s(13.5); font.weight: Font.Medium }
                }
            }
            Column {
                Label { text: "Levels reached"; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                Label { text: root.levelsText || "None"; color: root.levelsText ? (root.levelColors[0] ?? Theme.warn) : Theme.ok
                    font.pixelSize: Theme.s(13.5); font.weight: Font.Medium }
            }
        }
    }
}
