import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Rendimiento: qué anillos muestra la barra, cuándo se ponen rojos y cada cuánto se miden.
// Kernel, governor y servicios siguen en el Settings viejo.
Page {
    id: page
    title: "Performance"
    description: "Resource rings in the bar, warning levels and how often they're measured."
    readonly property var perf: Config.options.performance

    Section {
        icon: "monitoring"; title: "Bar indicators"
        SettingRow { divider: false; label: "RAM"; description: "Always shown in the bar"
            Label { text: Math.round(Resources.ram * 100) + "%"; color: Theme.textDim } }
        SettingRow { label: "CPU"
            Switch { checked: page.perf.showCpu; onToggled: page.perf.showCpu = !page.perf.showCpu } }
        SettingRow { label: "GPU"; description: Resources.gpuAvailable ? "AMD GPU found" : "No supported GPU found"
            Switch { enabled: Resources.gpuAvailable; checked: page.perf.showGpu; onToggled: page.perf.showGpu = !page.perf.showGpu } }
        SettingRow { label: "Values"; description: "Percentages next to each ring"
            Switch { checked: Config.options.bar.resourcesShowValues; onToggled: Config.options.bar.resourcesShowValues = !Config.options.bar.resourcesShowValues } }
        SettingRow { label: "Swap"; description: Resources.swapTotal > 0 ? "Swap in use (" + Resources.formatKb(Resources.swapTotal) + ")" : "This machine has no swap"
            Switch { checked: page.perf.showSwap; onToggled: page.perf.showSwap = !page.perf.showSwap } }
        SettingRow { label: "Network speeds"; description: "Download and upload, all interfaces"
            Switch { checked: page.perf.showNetwork; onToggled: page.perf.showNetwork = !page.perf.showNetwork } }
        SettingRow { label: "Hover details"; description: "CPU temperature, disks and network totals in a popup"; pending: true; Switch { checked: false } }
    }
    Section {
        icon: "warning"; title: "Warning levels"
        SettingRow { divider: false; label: "RAM"; ValueSlider { value: page.perf.warnRam; from: 50; to: 100; stepSize: 5; suffix: "%"; onMoved: v => page.perf.warnRam = v } }
        SettingRow { label: "CPU"; ValueSlider { value: page.perf.warnCpu; from: 50; to: 100; stepSize: 5; suffix: "%"; onMoved: v => page.perf.warnCpu = v } }
        SettingRow { label: "GPU"; ValueSlider { value: page.perf.warnGpu; from: 50; to: 100; stepSize: 5; suffix: "%"; onMoved: v => page.perf.warnGpu = v } }
    }
    Section {
        icon: "timer"; title: "Polling"
        SettingRow { divider: false; label: "Measure every"
            ValueSlider { value: page.perf.pollMs / 1000; from: 1; to: 10; stepSize: 0.5; decimals: 1; suffix: " s"; onMoved: v => page.perf.pollMs = Math.round(v * 1000) } }
    }
    Section {
        icon: "memory"; title: "System"
        SettingRow { divider: false; label: "Kernel, CPU governor and services"; description: "Still in the old Settings"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Open" } onClicked: Legacy.open("PerformanceConfig") } }
    }
}
