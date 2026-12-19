import QtQuick
import QtQuick.Shapes
import qs.common
import qs.common.widgets
import qs.services

// Anillos de CPU, RAM, swap y GPU con su porcentaje, y la velocidad de la red.
Row {
    id: root
    spacing: Theme.s(10)
    leftPadding: Theme.s(8)
    rightPadding: Theme.s(8)
    height: Theme.s(28)

    component Ring: Row {
        id: ring
        property string label
        property real value
        property int warn: 85
        spacing: Theme.s(5)
        anchors.verticalCenter: parent.verticalCenter
        Shape {
            width: Theme.s(16); height: Theme.s(16)
            anchors.verticalCenter: parent.verticalCenter
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Theme.layer4; strokeWidth: Theme.s(2.6); fillColor: "transparent"
                PathAngleArc { centerX: Theme.s(8); centerY: Theme.s(8); radiusX: Theme.s(6.5); radiusY: Theme.s(6.5); startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: ring.value * 100 >= ring.warn ? Theme.error : Theme.primary
                strokeWidth: Theme.s(2.6); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: Theme.s(8); centerY: Theme.s(8); radiusX: Theme.s(6.5); radiusY: Theme.s(6.5); startAngle: -90; sweepAngle: 360 * Math.max(0.01, ring.animated) }
            }
        }
        property real animated: value
        Behavior on animated { Anim { duration: 600 } }
        Label { visible: Config.options.bar.resourcesShowValues; text: ring.label; color: Theme.textDim; font.pixelSize: Theme.s(11); anchors.verticalCenter: parent.verticalCenter }
        Label { visible: Config.options.bar.resourcesShowValues; text: Math.round(ring.value * 100) + "%"; anchors.verticalCenter: parent.verticalCenter }
    }

    readonly property var perf: Config.options.performance
    Ring { label: "CPU"; value: Resources.cpu; warn: root.perf.warnCpu; visible: root.perf.showCpu }
    Ring { label: "RAM"; value: Resources.ram; warn: root.perf.warnRam }
    Ring { label: "Swap"; value: Resources.swap; warn: root.perf.warnRam; visible: root.perf.showSwap && Resources.swapTotal > 0 }
    Ring { label: "GPU"; value: Resources.gpu; warn: root.perf.warnGpu; visible: Resources.gpuAvailable && root.perf.showGpu }
    Row {
        visible: root.perf.showNetwork
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.s(2)
        Icon { text: "arrow_downward"; size: Theme.s(14); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
        Label { width: Theme.s(58); text: Resources.formatRate(Resources.netDown); font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
        Icon { text: "arrow_upward"; size: Theme.s(14); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
        Label { width: Theme.s(58); text: Resources.formatRate(Resources.netUp); font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
    }
}
