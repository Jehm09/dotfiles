pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// CPU, GPU, RAM and swap: current usage and a graph of the chosen one over the last minutes.
Column {
    id: root
    property bool inPiece: false
    property string metric: "cpu"
    spacing: Theme.s(8)
    Component.onCompleted: Resources.tempWatchers++
    Component.onDestruction: Resources.tempWatchers--

    function degrees(t) { return isNaN(t) ? "" : ` · ${Math.round(t)}°`; }
    readonly property var metrics: [
        { id: "cpu", name: "CPU" + degrees(Resources.cpuTemp), value: Resources.cpu, history: Resources.cpuHistory, detail: `${Resources.cpuThreads} threads`, on: true },
        { id: "gpu", name: "GPU" + degrees(Resources.gpuTemp), value: Resources.gpu, history: Resources.gpuHistory, detail: Resources.gpuName, on: Resources.gpuAvailable },
        { id: "ram", name: "RAM", value: Resources.ram, history: Resources.ramHistory, detail: used(Resources.ram, Resources.ramTotal), on: true },
        { id: "swap", name: "Swap", value: Resources.swap, history: Resources.swapHistory, detail: used(Resources.swap, Resources.swapTotal), on: Resources.swapTotal > 0 }
    ].filter(m => m.on)
    readonly property var current: metrics.find(m => m.id === metric) ?? metrics[0]
    function used(part, total) { return `${Resources.formatKb(part * total)} of ${Resources.formatKb(total)}`; }

    PanelHeader { panel: "resources"; title: "Performance"; inPiece: root.inPiece }
    Row {
        width: parent.width
        spacing: Theme.s(4)
        Repeater {
            model: root.metrics.map(m => m.id)
            Rectangle {
                id: tile
                required property string modelData
                readonly property var m: root.metrics.find(x => x.id === modelData) ?? root.metrics[0]
                width: (root.width - Theme.s(4) * (root.metrics.length - 1)) / root.metrics.length
                height: Theme.s(50)
                radius: Theme.radiusControl
                color: root.metric === modelData ? Theme.layer3 : hover.hovered ? Theme.layer2 : "transparent"
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.metric = tile.modelData }
                Column {
                    anchors { left: parent.left; right: parent.right; leftMargin: Theme.s(8); rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
                    Label { width: parent.width; text: tile.m.name; color: Theme.textDim; font.pixelSize: Theme.s(11) }
                    Label { text: Math.round(tile.m.value * 100) + "%"; color: Theme.textHi; font.pixelSize: Theme.s(18); font.weight: Font.Medium }
                }
            }
        }
    }
    Rectangle {
        width: parent.width; height: Theme.s(64)
        radius: Theme.radiusControl
        color: Theme.layer2
        Canvas {
            id: graph
            anchors { fill: parent; margins: Theme.s(4) }
            readonly property var values: root.current.history
            readonly property color line: Theme.primary
            onValuesChanged: requestPaint()
            onLineChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d"), v = values;
                ctx.reset();
                if (v.length < 2) return;
                const step = width / (Resources.historyLength - 1);
                // Right-aligned: the newest at the edge
                const x = i => width - (v.length - 1 - i) * step, y = val => height - Math.max(0, Math.min(1, val)) * (height - 4) - 2;
                ctx.beginPath();
                for (let i = 0; i < v.length; i++) i === 0 ? ctx.moveTo(x(i), y(v[i])) : ctx.lineTo(x(i), y(v[i]));
                ctx.strokeStyle = line;
                ctx.lineWidth = 2;
                ctx.stroke();
                ctx.lineTo(x(v.length - 1), height);
                ctx.lineTo(x(0), height);
                ctx.closePath();
                ctx.fillStyle = Qt.rgba(line.r, line.g, line.b, 0.18);
                ctx.fill();
            }
        }
    }
    Label { width: parent.width; text: root.current.detail; color: Theme.textDim; font.pixelSize: Theme.s(12) }
}
