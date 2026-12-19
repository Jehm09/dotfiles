pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Uso de CPU, RAM, swap y GPU (0–1), con historial para gráficos. Se lee cada 3 s de /proc y sysfs, sin procesos externos salvo
// una vez al arrancar para encontrar la GPU AMD.
Singleton {
    id: root
    property real cpu: 0
    property real ram: 0
    property real gpu: 0
    property real swap: 0
    property bool gpuAvailable: gpuFile.path !== ""
    // Totales para mostrar ("de 31.2 GB"), en kB, y cantidad de hilos de CPU
    property real ramTotal: 0
    property real swapTotal: 0
    property int cpuThreads: 0
    // Red: bytes por segundo, sumando todas las interfaces salvo lo
    property real netDown: 0
    property real netUp: 0
    property var lastNet: null
    function readNet() {
        let rx = 0, tx = 0;
        for (const l of netFile.text().split("\n").slice(2)) {
            const [name, rest] = l.split(":");
            if (!rest || name.trim() === "lo") continue;
            const f = rest.trim().split(/\s+/).map(Number);
            rx += f[0]; tx += f[8];
        }
        const now = Date.now();
        if (root.lastNet) {
            const dt = (now - root.lastNet.t) / 1000;
            if (dt > 0) { root.netDown = Math.max(0, (rx - root.lastNet.rx) / dt); root.netUp = Math.max(0, (tx - root.lastNet.tx) / dt); }
        }
        root.lastNet = { rx, tx, t: now };
    }
    function formatRate(bps) { return bps >= 1048576 ? (bps / 1048576).toFixed(1) + " MB/s" : bps >= 1024 ? Math.round(bps / 1024) + " kB/s" : Math.round(bps) + " B/s"; }

    // Últimas `historyLength` lecturas, la más nueva al final
    readonly property int historyLength: 60
    property var cpuHistory: []
    property var ramHistory: []
    property var swapHistory: []
    function push(list, v) { const out = list.concat([v]); return out.length > historyLength ? out.slice(-historyLength) : out; }
    function formatKb(kb) { return kb >= 1048576 ? (kb / 1048576).toFixed(1) + " GB" : Math.round(kb / 1024) + " MB"; }

    property var lastCpu: null

    function readCpu() {
        const lines = statFile.text().split("\n");
        root.cpuThreads = lines.filter(l => /^cpu\d/.test(l)).length;
        const line = lines[0].trim().split(/\s+/).slice(1).map(Number);
        const idle = line[3] + (line[4] || 0);
        const total = line.reduce((a, b) => a + b, 0);
        if (root.lastCpu) {
            const dt = total - root.lastCpu.total;
            if (dt > 0) root.cpu = 1 - (idle - root.lastCpu.idle) / dt;
        }
        root.lastCpu = { idle, total };
    }

    function readRam() {
        const t = memFile.text();
        const get = k => Number((t.match(new RegExp("^" + k + ":\\s+(\\d+)", "m")) || [0, 0])[1]);
        const total = get("MemTotal");
        if (total > 0) root.ram = 1 - get("MemAvailable") / total;
        root.ramTotal = total;
        root.swapTotal = get("SwapTotal");
        root.swap = root.swapTotal > 0 ? 1 - get("SwapFree") / root.swapTotal : 0;
    }

    // blockLoading: text() justo después de reload() ya trae la lectura nueva, no la anterior
    FileView { id: statFile; path: "/proc/stat"; blockLoading: true }
    FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true }
    FileView { id: netFile; path: "/proc/net/dev"; blockLoading: true }
    FileView { id: gpuFile; path: "" }

    Process {
        running: true
        command: ["bash", "-c", "for d in /sys/class/drm/card*/device/gpu_busy_percent; do [ -r \"$d\" ] && echo \"$d\" && exit; done"]
        stdout: StdioCollector { onStreamFinished: gpuFile.path = text.trim() }
    }

    Timer {
        interval: Math.max(500, Config.options.performance.pollMs)
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            statFile.reload(); memFile.reload();
            root.readCpu(); root.readRam();
            if (Config.options.performance.showNetwork) { netFile.reload(); root.readNet(); }
            root.cpuHistory = root.push(root.cpuHistory, root.cpu);
            root.ramHistory = root.push(root.ramHistory, root.ram);
            root.swapHistory = root.push(root.swapHistory, root.swap);
            if (gpuFile.path !== "") { gpuFile.reload(); root.gpu = Number(gpuFile.text().trim()) / 100 || 0; }
        }
    }
}
