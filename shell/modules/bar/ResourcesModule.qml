import QtQuick
import QtQuick.Shapes
import qs.common
import qs.common.widgets
import qs.services

// Anillos de CPU, RAM, swap y GPU con su porcentaje, y la velocidad de la red. Al dejar el mouse
// encima, un popup con temperaturas, discos y lo que va de red desde el arranque.
Row {
    id: root
    spacing: Theme.s(10)
    leftPadding: Theme.s(8)
    rightPadding: Theme.s(8)
    height: Theme.s(28)

    component Ring: Row {
        id: ring
        property string label
        property string icon
        property real value
        property int warn: 85
        property bool enabledRing: true
        // "Solo en alerta": aparece al pasar su umbral y sigue unos segundos después de bajar, para no parpadear
        readonly property bool hot: value * 100 >= warn
        onHotChanged: if (!hot) cooldown.restart()
        Timer { id: cooldown; interval: 8000 }
        // Se calcula aparte de `visible`: si el módulo entero está oculto, `visible` de los hijos también da false
        readonly property bool wanted: enabledRing && (!Config.options.performance.onlyOnWarn || hot || cooldown.running)
        visible: wanted
        spacing: Theme.s(5)
        anchors.verticalCenter: parent.verticalCenter
        // Con letra o ícono, el anillo crece y lo lleva adentro (mockup 17, opción A)
        readonly property string mode: Config.options.performance.ringLabels
        readonly property bool inside: mode === "letter" || mode === "icon"
        readonly property real size: Theme.s(inside ? 22 : 16)
        readonly property real stroke: Theme.s(inside ? 2.2 : 2.6)
        Item {
            width: ring.size; height: ring.size
            anchors.verticalCenter: parent.verticalCenter
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Theme.layer4; strokeWidth: ring.stroke; fillColor: "transparent"
                    PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: (ring.size - ring.stroke) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeColor: ring.hot ? Theme.error : Theme.primary
                    strokeWidth: ring.stroke; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: ring.size / 2; centerY: ring.size / 2; radiusX: (ring.size - ring.stroke) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * Math.max(0.01, ring.animated) }
                }
            }
            Icon { visible: ring.mode === "icon"; anchors.centerIn: parent; text: ring.icon; size: Theme.s(12); fill: true; color: ring.hot ? Theme.error : Theme.text }
            Label { visible: ring.mode === "letter"; anchors.centerIn: parent; text: ring.label[0]; font.pixelSize: Theme.s(10); font.weight: Font.Bold; color: ring.hot ? Theme.error : Theme.textHi }
        }
        property real animated: value
        // Solo se anima si se ve y el cambio se nota: oculto ("Only on warning") o por 1-2% redibujaba las dos
        // barras a 144-180 Hz durante 600 ms cada 2 s, para nada
        Behavior on animated { enabled: ring.visible && Math.abs(ring.value - ring.animated) >= 0.02; Anim { duration: 600 } }
        // Identificador: texto (CPU/RAM…) o ícono, según Settings → Performance
        Label { visible: Config.options.performance.ringLabels === "text"; text: ring.label; color: Theme.textDim; font.pixelSize: Theme.s(11); anchors.verticalCenter: parent.verticalCenter }
        Label { visible: Config.options.bar.resourcesShowValues; text: Math.round(ring.value * 100) + "%"; anchors.verticalCenter: parent.verticalCenter }
    }

    readonly property var perf: Config.options.performance

    HoverHandler { id: hover; enabled: root.perf.hoverDetails; cursorShape: Qt.PointingHandCursor }
    // Clic en los anillos: System monitor
    TapHandler { onTapped: { details.open = false; GlobalState.openSettings("monitor"); } }
    Timer { interval: 400; running: hover.hovered; onTriggered: details.open = true }
    Connections { target: hover; function onHoveredChanged() { if (!hover.hovered) details.open = false; } }
    Component.onDestruction: if (details.open) Resources.detailsWatchers--

    component Meter: Column {
        id: meter
        property string icon
        property string label
        property string value
        property real fraction
        property bool warn: false
        width: parent.width
        spacing: Theme.s(5)
        Item {
            width: parent.width; height: Theme.s(18)
            Icon { id: meterIcon; text: meter.icon; size: Theme.s(16); color: meter.warn ? Theme.error : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
            Label { anchors { left: meterIcon.right; leftMargin: Theme.s(8); verticalCenter: parent.verticalCenter } text: meter.label; color: Theme.textHi; elide: Text.ElideMiddle
                width: Math.min(implicitWidth, parent.width - meterValue.implicitWidth - Theme.s(40)) }
            Label { id: meterValue; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: meter.value; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
        }
        ProgressBar { width: parent.width; value: meter.fraction; fillColor: meter.warn ? Theme.error : Theme.primary }
    }
    component Heading: Label { topPadding: Theme.s(4); font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; color: Theme.textDim }

    function temp(t) { return isNaN(t) ? "" : Math.round(t) + " °C · "; }

    BarPopup {
        id: details
        anchorItem: root
        centered: true
        grab: false
        padding: Theme.s(14)
        onOpenChanged: Resources.detailsWatchers += open ? 1 : -1
        lazyContent: Component {
            Column {
                width: Theme.s(290)
                spacing: Theme.s(10)
                Meter { icon: "memory"; label: `CPU · ${Resources.cpuThreads} threads`; value: root.temp(Resources.cpuTemp) + Math.round(Resources.cpu * 100) + "%"
                    fraction: Resources.cpu; warn: Resources.cpu * 100 >= root.perf.warnCpu }
                Meter { icon: "memory_alt"; label: "RAM"; value: `${Resources.formatKb(Resources.ram * Resources.ramTotal)} / ${Resources.formatKb(Resources.ramTotal)}`
                    fraction: Resources.ram; warn: Resources.ram * 100 >= root.perf.warnRam }
                Meter { visible: Resources.swapTotal > 0; icon: "swap_horiz"; label: "Swap"
                    value: `${Resources.formatKb(Resources.swap * Resources.swapTotal)} / ${Resources.formatKb(Resources.swapTotal)}`; fraction: Resources.swap }
                Meter { visible: Resources.gpuAvailable; icon: "developer_board"; label: `GPU · ${Resources.gpuName}`; value: root.temp(Resources.gpuTemp) + Math.round(Resources.gpu * 100) + "%"
                    fraction: Resources.gpu; warn: Resources.gpu * 100 >= root.perf.warnGpu }

                Heading { visible: Resources.disks.length > 0; text: "DISKS" }
                Repeater {
                    model: Resources.disks
                    Meter {
                        required property var modelData
                        icon: "hard_drive"; label: modelData.mount
                        value: `${Resources.formatBytes(modelData.used)} / ${Resources.formatBytes(modelData.size)}`
                        fraction: modelData.size > 0 ? modelData.used / modelData.size : 0
                        warn: fraction >= 0.9
                    }
                }

                Heading { text: "NETWORK SINCE BOOT" }
                Row {
                    spacing: Theme.s(14)
                    Row { spacing: Theme.s(4)
                        Icon { text: "arrow_downward"; size: Theme.s(15); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: Resources.formatBytes(Resources.netRxTotal); anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "· " + Resources.formatRate(Resources.netDown); color: Theme.textDim; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter } }
                    Row { spacing: Theme.s(4)
                        Icon { text: "arrow_upward"; size: Theme.s(15); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: Resources.formatBytes(Resources.netTxTotal); anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "· " + Resources.formatRate(Resources.netUp); color: Theme.textDim; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter } }
                }
            }
        }
    }
    Ring { id: cpuRing; label: "CPU"; icon: "memory"; value: Resources.cpu; warn: root.perf.warnCpu; enabledRing: root.perf.showCpu }
    Ring { id: ramRing; label: "RAM"; icon: "memory_alt"; value: Resources.ram; warn: root.perf.warnRam }
    Ring { id: swapRing; label: "Swap"; icon: "swap_horiz"; value: Resources.swap; warn: root.perf.warnRam; enabledRing: root.perf.showSwap && Resources.swapTotal > 0 }
    Ring { id: gpuRing; label: "GPU"; icon: "developer_board"; value: Resources.gpu; warn: root.perf.warnGpu; enabledRing: Resources.gpuAvailable && root.perf.showGpu }
    // Sin nada a la vista (todo bajo su umbral en modo "solo en alerta") no ocupa lugar en la barra
    readonly property bool shown: cpuRing.wanted || ramRing.wanted || swapRing.wanted || gpuRing.wanted || root.perf.showNetwork
    Row {
        id: netRow
        visible: root.perf.showNetwork
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.s(2)
        Icon { text: "arrow_downward"; size: Theme.s(14); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
        Label { width: Theme.s(58); text: Resources.formatRate(Resources.netDown); font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
        Icon { text: "arrow_upward"; size: Theme.s(14); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
        Label { width: Theme.s(58); text: Resources.formatRate(Resources.netUp); font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
    }
}
