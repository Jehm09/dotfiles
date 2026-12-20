pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Reproductor "activo": el que está sonando; si no, el último que sonó (o uno en pausa con pista).
// Los atajos de medios van por acá (ipc mpris) para no depender del orden alfabético de playerctl.
Singleton {
    id: root
    readonly property var players: Mpris.players.values
    // Reproductores en el orden en que sonaron por última vez (el más reciente primero)
    property var history: []
    function hasTrack(p) { return !!p && !!p.trackTitle; }
    // El activo: el que suena (si hay varios, el que empezó último); si nada suena, el último que sonó
    // y que todavía existe con una pista (al cerrar un video de Brave vuelve a Glassy, Spotify…).
    readonly property var player: {
        const alive = history.filter(p => players.includes(p));
        return alive.find(p => p.isPlaying && hasTrack(p))
            ?? players.find(p => p.isPlaying && hasTrack(p))
            ?? alive.find(p => hasTrack(p))
            ?? players.find(p => p.playbackState === MprisPlaybackState.Paused && hasTrack(p))
            ?? null;
    }

    // Duración de la pista según su metadata (µs → s); `length` de Quickshell puede quedar con la del video anterior.
    // Chromium/Brave mandan INT64_MAX en los directos: más de una semana cuenta como "sin duración".
    function trackLength(p) {
        const us = Number(p?.metadata?.["mpris:length"] ?? 0);
        return us > 0 && us < 7 * 86400 * 1e6 ? us / 1e6 : 0;
    }
    // Transmisión en vivo: sin duración (Twitch/Kick) o con una duración que crece al ritmo del reloj
    // (los directos de YouTube informan la ventana que ya se emitió).
    function isLive(p) {
        if (!p || p.playbackState === MprisPlaybackState.Stopped || !hasTrack(p)) return false;
        return trackLength(p) === 0 || growing.some(g => g.player === p && g.title === p.trackTitle);
    }
    // `var`: al recargar, el motor viejo la reevalúa a medio desarmar ("Unable to assign [undefined] to bool")
    readonly property var live: growing, isLive(player)

    // Directos con duración creciente: se miden cada pocos segundos mientras suenan
    property var growing: []
    property var lastSample: ({})
    Timer {
        interval: 4000; repeat: true
        running: root.players.some(p => p.isPlaying)
        onTriggered: {
            const now = Date.now(), next = {};
            let found = root.growing.filter(g => root.players.includes(g.player) && g.title === g.player.trackTitle);
            for (const p of root.players) {
                if (!p.isPlaying || !root.hasTrack(p)) continue;
                const key = p.dbusName, len = root.trackLength(p), prev = root.lastSample[key];
                next[key] = { title: p.trackTitle, len, at: now };
                if (!prev || prev.title !== p.trackTitle || len === 0) continue;
                const grew = len - prev.len, elapsed = (now - prev.at) / 1000;
                if (grew > elapsed * 0.5 && grew < elapsed * 2 && !found.some(g => g.player === p))
                    found = [...found, { player: p, title: p.trackTitle }];
            }
            root.lastSample = next;
            if (found.length !== root.growing.length || found.some((g, i) => g !== root.growing[i])) root.growing = found;
        }
    }

    Instantiator {
        model: Mpris.players
        Connections {
            required property var modelData
            target: modelData
            function onIsPlayingChanged() {
                if (modelData.isPlaying) root.history = [modelData, ...root.history.filter(p => p !== modelData)];
            }
        }
    }

    IpcHandler {
        target: "mpris"
        function playPause(): void { root.player?.togglePlaying(); }
        function previous(): void { root.player?.previous(); }
        function next(): void { root.player?.next(); }
        // Diagnóstico: qs ipc -p ~/.config/quickshell/shell call mpris dump
        function dump(): string {
            return root.players.map(p => [p === root.player ? "*" : " ", p.dbusName, p.isPlaying ? "playing" : "paused",
                p.trackTitle, `${Math.round(p.position)}/${Math.round(root.trackLength(p))}s`].join(" | ")).join("\n");
        }
    }
}
