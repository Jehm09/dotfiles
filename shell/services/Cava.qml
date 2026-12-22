pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Espectro de lo que suena (cava, como el shell viejo). Corre solo si algo a la vista lo pide (hold) y hay
// música sonando; al pausar sigue 1,5 s para que las barras bajen solas en vez de cortarse. Con always corre
// aunque no haya reproductor (reconocer canción: lo que suene en cualquier app).
Singleton {
    id: root
    readonly property int bars: 36
    // 0–1 por barra, de graves a agudos ([] si no corre)
    property var values: []
    // Promedio de los graves (para que la carátula "lata")
    readonly property real bass: values.length ? (values[0] + values[1] + values[2] + values[3]) / 4 : 0

    property var holders: ({})
    function hold(key: string, on: bool, always: bool): void {
        const value = on ? (always ? "always" : true) : undefined;
        if (holders[key] === value) return;
        const h = Object.assign({}, holders);
        if (on) h[key] = value; else delete h[key];
        holders = h;
    }
    // n barras promediando grupos (para el chip de la barra)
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
