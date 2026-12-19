pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// CPU, RAM y swap: el uso actual y un gráfico de los últimos minutos.
OverlayWidget {
    id: root
    widgetId: "resources"
    minWidth: Theme.s(300)
    minHeight: Theme.s(190)
    defaultWidth: Theme.s(360)

    property string tab: "cpu"
    readonly property var tabs: ({
        cpu: { value: Resources.cpu, history: Resources.cpuHistory, of: Resources.cpuThreads + " threads" },
        ram: { value: Resources.ram, history: Resources.ramHistory, of: "of " + Resources.formatKb(Resources.ramTotal) },
        swap: { value: Resources.swap, history: Resources.swapHistory, of: Resources.swapTotal > 0 ? "of " + Resources.formatKb(Resources.swapTotal) : "No swap" }
    })
    readonly property var current: tabs[tab]

    Segmented {
        id: picker
        x: Theme.s(4); y: Theme.s(4)
        options: [{ value: "cpu", label: "CPU", icon: "planner_review" }, { value: "ram", label: "RAM", icon: "memory" }, { value: "swap", label: "Swap", icon: "swap_horiz" }]
        value: root.tab
        onPicked: v => root.tab = v
    }

    Column {
        id: numbers
        anchors { left: parent.left; leftMargin: Theme.s(8); top: picker.bottom; topMargin: Theme.s(12) }
        width: Theme.s(96)
        Label { text: (root.current.value * 100).toFixed(1) + "%"; color: Theme.textHi; font.pixelSize: Theme.s(26); font.weight: Font.Medium }
        Label { width: parent.width; text: root.current.of; color: Theme.textDim; font.pixelSize: Theme.s(12) }
    }

    Rectangle {
        anchors { left: numbers.right; leftMargin: Theme.s(10); right: parent.right; rightMargin: Theme.s(4); top: picker.bottom; topMargin: Theme.s(12); bottom: parent.bottom; bottomMargin: Theme.s(4) }
        radius: Theme.radiusControl
        color: Theme.layer2
        clip: true
        Canvas {
            id: graph
            anchors.fill: parent
            readonly property var values: root.current.history
            readonly property color line: Theme.primary
            onValuesChanged: requestPaint()
            onLineChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const n = Resources.historyLength, step = width / (n - 1), v = values;
                if (v.length < 2) return;
                // Alineado a la derecha: lo más nuevo en el borde
                const x = i => width - (v.length - 1 - i) * step, y = val => height - Math.max(0, Math.min(1, val)) * (height - 4) - 2;
                ctx.beginPath();
                ctx.moveTo(x(0), height);
                for (let i = 0; i < v.length; i++) ctx.lineTo(x(i), y(v[i]));
                ctx.lineTo(x(v.length - 1), height);
                ctx.closePath();
                const rgba = a => `rgba(${Math.round(line.r * 255)}, ${Math.round(line.g * 255)}, ${Math.round(line.b * 255)}, ${a})`;
                ctx.fillStyle = rgba(0.22);
                ctx.fill();
                ctx.beginPath();
                for (let i = 0; i < v.length; i++) i === 0 ? ctx.moveTo(x(i), y(v[i])) : ctx.lineTo(x(i), y(v[i]));
                ctx.strokeStyle = rgba(1);
                ctx.lineWidth = 2;
                ctx.stroke();
            }
        }
    }
}
