pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// CPU, RAM, swap and GPU usage (0–1), with history for graphs. Read every 3 s from /proc and sysfs. The GPU can be
// the AMD one (sysfs) or the NVIDIA one (nvidia-smi in a loop, a single process); which one is performance.barGpu.
Singleton {
    id: root
    property real cpu: 0
    property real ram: 0
    property real gpu: 0
    property real swap: 0
    // Ring GPU: "nvidia" or "amd" depending on performance.barGpu and what's available
    property bool hasNvidia: false
    readonly property bool hasAmd: gpuFile.path !== ""
    readonly property string gpuSource: {
        const want = Config.options.performance.barGpu;
        if (want === "amd" && hasAmd) return "amd";
        if ((want === "nvidia" || want === "auto") && hasNvidia) return "nvidia";
        return hasAmd ? "amd" : "";
    }
    readonly property bool gpuAvailable: gpuSource !== ""
    readonly property string gpuName: gpuSource === "nvidia" ? nvidiaName : gpuSource === "amd" ? "AMD GPU" : ""
    property string nvidiaName: ""
    // Totals to display ("of 31.2 GB"), in kB, and number of CPU threads
    property real ramTotal: 0
    property real swapTotal: 0
    property int cpuThreads: 0
    // Network: bytes per second, summing every interface except lo
    property real netDown: 0
    property real netUp: 0
    property var lastNet: null
    property real netRxTotal: 0         // bytes since boot
    property real netTxTotal: 0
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
        root.netRxTotal = rx; root.netTxTotal = tx;
    }
    function formatBytes(b) { return b >= 1099511627776 ? (b / 1099511627776).toFixed(2) + " TB" : b >= 1073741824 ? (b / 1073741824).toFixed(1) + " GB" : Math.round(b / 1048576) + " MB"; }
    function formatRate(bps) { return bps >= 1048576 ? (bps / 1048576).toFixed(1) + " MB/s" : bps >= 1024 ? Math.round(bps / 1024) + " kB/s" : Math.round(bps) + " B/s"; }

    // Last `historyLength` readings, newest at the end
    readonly property int historyLength: 60
    property var cpuHistory: []
    property var gpuHistory: []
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

    // blockLoading: text() right after reload() already has the new reading, not the previous one
    FileView { id: statFile; path: "/proc/stat"; blockLoading: true }
    FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true }
    FileView { id: netFile; path: "/proc/net/dev"; blockLoading: true }
    FileView { id: gpuFile; path: "" }

    // Details (hover popup): temperatures, disks and network totals. Only read while
    // someone is looking (detailsWatchers > 0).
    property int detailsWatchers: 0
    readonly property bool detailsActive: detailsWatchers > 0
    property real cpuTemp: NaN          // °C
    property real gpuTemp: NaN
    property var disks: []              // [{ mount, size, used }] in bytes
    FileView { id: cpuTempFile; path: ""; blockLoading: true }
    FileView { id: gpuTempFile; path: ""; blockLoading: true }
    function readTemp(file) { const v = Number(file.text().trim()); return file.path && v > 0 ? v / 1000 : NaN; }
    function readDetails() {
        if (cpuTempFile.path) { cpuTempFile.reload(); root.cpuTemp = root.readTemp(cpuTempFile); }
        if (root.gpuSource === "nvidia") root.gpuTemp = root.nvidiaTemp;
        else if (gpuTempFile.path) { gpuTempFile.reload(); root.gpuTemp = root.readTemp(gpuTempFile); }
        if (!Config.options.performance.showNetwork) { netFile.reload(); root.readNet(); }
        if (!diskProc.running) diskProc.running = true;
    }
    onDetailsActiveChanged: if (detailsActive) readDetails()
    // Temperatures only (temperature alerts): no df or network
    property int tempWatchers: 0
    function readTemps() {
        if (cpuTempFile.path) { cpuTempFile.reload(); root.cpuTemp = root.readTemp(cpuTempFile); }
        if (root.gpuSource === "nvidia") root.gpuTemp = root.nvidiaTemp;
        else if (gpuTempFile.path) { gpuTempFile.reload(); root.gpuTemp = root.readTemp(gpuTempFile); }
    }
    // hwmon numbers change between boots: search by name (AMD k10temp / Intel coretemp, amdgpu)
    Process {
        running: true
        command: ["bash", "-c", `
            for h in /sys/class/hwmon/hwmon*; do
                case "$(cat "$h/name" 2>/dev/null)" in
                    k10temp|coretemp|zenpower) [ -z "$cpu" ] && cpu="$h/temp1_input" ;;
                    amdgpu) [ -z "$gpu" ] && gpu="$h/temp1_input" ;;
                esac
            done
            echo "$cpu"; echo "$gpu"`]
        stdout: StdioCollector { onStreamFinished: { const [cpu, gpu] = text.split("\n"); cpuTempFile.path = cpu ?? ""; gpuTempFile.path = gpu ?? ""; } }
    }
    Process {
        id: diskProc
        command: ["df", "-B1", "--output=target,size,used", "-x", "tmpfs", "-x", "devtmpfs", "-x", "efivarfs", "-x", "overlay", "-x", "squashfs"]
        stdout: StdioCollector {
            onStreamFinished: root.disks = text.split("\n").slice(1).map(l => l.trim().split(/\s+/))
                .filter(f => f.length === 3 && !f[0].startsWith("/var/lib/docker") && !f[0].startsWith("/snap"))
                .map(f => ({ mount: f[0], size: Number(f[1]), used: Number(f[2]) }))
                // btrfs repeats the same volume for each mounted subvolume: one per size+usage
                .filter((d, i, all) => all.findIndex(o => o.size === d.size && o.used === d.used) === i)
        }
    }

    Process {
        running: true
        command: ["bash", "-c", "for d in /sys/class/drm/card*/device/gpu_busy_percent; do [ -r \"$d\" ] && echo \"$d\" && exit; done"]
        stdout: StdioCollector { onStreamFinished: gpuFile.path = text.trim() }
    }
    Process {
        running: true
        command: ["sh", "-c", "command -v nvidia-smi >/dev/null && nvidia-smi --query-gpu=name --format=csv,noheader | head -1"]
        stdout: StdioCollector { onStreamFinished: { const n = text.trim(); root.hasNvidia = n !== ""; root.nvidiaName = n.replace(/^NVIDIA\s+(GeForce\s+)?/, ""); } }
    }
    // NVIDIA: nvidia-smi prints usage and temperature every pollMs while it's the ring GPU
    Process {
        running: root.gpuSource === "nvidia"
        command: ["nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu", "--format=csv,noheader,nounits", "-lms", String(Math.max(500, Config.options.performance.pollMs))]
        stdout: SplitParser {
            onRead: line => {
                const [util, temp] = line.split(",").map(x => Number(x.trim()));
                if (!isNaN(util)) root.gpu = util / 100;
                if (!isNaN(temp)) root.nvidiaTemp = temp;
            }
        }
    }
    property real nvidiaTemp: NaN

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
            if (root.gpuSource === "amd") { gpuFile.reload(); root.gpu = Number(gpuFile.text().trim()) / 100 || 0; }
            root.gpuHistory = root.push(root.gpuHistory, root.gpu);
            if (root.detailsActive) root.readDetails();
            else if (root.tempWatchers > 0) root.readTemps();
        }
    }
}
