pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Spectrum of what's playing (cava). Runs only if something visible asks for it (hold) and music is
// playing; after pausing it keeps going 1.5 s so the bars drop smoothly instead of cutting. With always it runs
// even without a player (song recognition: whatever plays in any app).
Singleton {
    id: root
    readonly property int bars: 36
    // 0–1 per bar, low to high ([] when not running)
    property var values: []
    // Bass average (to make the cover art "beat")
    readonly property real bass: values.length ? (values[0] + values[1] + values[2] + values[3]) / 4 : 0

    property var holders: ({})
    function hold(key: string, on: bool, always: bool): void {
        const value = on ? (always ? "always" : true) : undefined;
        if (holders[key] === value) return;
        const h = Object.assign({}, holders);
        if (on) h[key] = value; else delete h[key];
        holders = h;
    }
    // n bars averaging groups (for the bar chip)
    function grouped(n: int): var {
        if (!values.length) return [];
        const size = values.length / n, out = [];
        for (let i = 0; i < n; i++) {
            let sum = 0;
            for (let j = Math.floor(i * size); j < Math.floor((i + 1) * size); j++) sum += values[j];
            out.push(sum / Math.max(1, Math.floor((i + 1) * size) - Math.floor(i * size)));
        }
        return out;
    }

    readonly property bool playing: Media.player?.isPlaying ?? false
    readonly property bool wanted: Object.keys(holders).length > 0
    readonly property bool always: Object.values(holders).includes("always")
    onPlayingChanged: if (!playing) tail.restart()
    Timer { id: tail; interval: 1500 }

    Process {
        id: proc
        running: root.always || (root.wanted && (root.playing || tail.running))
        command: ["cava", "-p", Paths.scripts + "/media/cava.conf"]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(";");
                const v = new Array(root.bars);
                for (let i = 0; i < root.bars; i++) v[i] = Math.min(1, (parseInt(parts[i]) || 0) / 100);
                root.values = v;
            }
        }
        onRunningChanged: if (!running) root.values = []
    }
}
