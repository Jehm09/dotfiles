pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// System monitor data (Settings). Sampling (scripts/monitor/sample.py, one JSON line per second)
// runs only while someone is looking (watchers > 0); the history (up to 15 min) lives in memory and is cleared
// when the page closes.
Singleton {
    id: root
    property int watchers: 0
    readonly property bool active: watchers > 0
    property bool paused: false
    readonly property int maxSamples: 900

    property var last: null               // last full sample
    property int procSamples: 0
    property var procs: null              // { apps, all } (every 3 s)
    property string cpuModel: ""
    property int cpuThreads: 0
    property var ramModules: null         // { count, size, type, speed, base, profile } (once)
    // Histories (0–100 except the bytes/s ones)
    property var hCpu: []
    property var hSys: []
    property var hRam: []
    property var hSwap: []
    property var hGpu: ({})               // id → [uso %]
    property var hVram: ({})              // id → [VRAM %]
    property var hDisk: ({})              // dev → [bytes/s lectura+escritura]
    property var hDiskTotal: []
    property var hDown: []
    property var hUp: []

    function push(list, v) { const out = list.concat([v]); return out.length > maxSamples ? out.slice(-maxSamples) : out; }
    function pushMap(map, key, v) { const out = Object.assign({}, map); out[key] = push(map[key] ?? [], v); return out; }

    onActiveChanged: if (!active) {
        last = null; procs = null; procSamples = 0;
        hCpu = []; hSys = []; hRam = []; hSwap = []; hGpu = {}; hVram = {}; hDisk = {}; hDiskTotal = []; hDown = []; hUp = [];
    }

    function ingest(s) {
        if (s.cpu.model) { root.cpuModel = s.cpu.model; root.cpuThreads = s.cpu.nthreads; }
        if (s.mem.modules) root.ramModules = s.mem.modules;
        if (s.procs) { root.procs = s.procs; root.procSamples++; }
        root.last = s;
        if (root.paused) return;
        root.hCpu = push(hCpu, s.cpu.total);
        root.hSys = push(hSys, s.cpu.system);
        root.hRam = push(hRam, s.mem.total > 0 ? s.mem.used / s.mem.total * 100 : 0);
        const swTotal = s.mem.swaps.reduce((a, w) => a + w.size, 0), swUsed = s.mem.swaps.reduce((a, w) => a + w.used, 0);
        root.hSwap = push(hSwap, swTotal > 0 ? swUsed / swTotal * 100 : 0);
        let g = hGpu, v = hVram;
        for (const gpu of s.gpus) {
            g = pushMap(g, gpu.id, gpu.util ?? 0);
            v = pushMap(v, gpu.id, gpu.vramTotal > 0 ? gpu.vramUsed / gpu.vramTotal * 100 : 0);
        }
        root.hGpu = g; root.hVram = v;
        let d = hDisk, sum = 0;
        for (const disk of s.disks) { d = pushMap(d, disk.dev, disk.read + disk.write); sum += disk.read + disk.write; }
        root.hDisk = d;
        root.hDiskTotal = push(hDiskTotal, sum);
        root.hDown = push(hDown, s.net.down);
        root.hUp = push(hUp, s.net.up);
    }

    Process {
        running: root.active
        command: ["python3", "-B", Quickshell.shellPath("scripts/monitor/sample.py")]
        stdout: SplitParser {
            onRead: line => { try { root.ingest(JSON.parse(line)); } catch (e) {} }
        }
    }
}
