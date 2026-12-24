pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.common

// "Active" player: the one playing; otherwise the last one that played (or a paused one with a track).
// Media keys go through here (ipc mpris) so they don't depend on playerctl's alphabetical order.
Singleton {
    id: root
    readonly property var players: Mpris.players.values
    // Players in the order they last played (most recent first)
    property var history: []
    function hasTrack(p) { return !!p && !!p.trackTitle; }
    // The active one: the one playing (if several, the last to start); if nothing plays, the last one that played
    // and still exists with a track (closing a Brave video goes back to Glassy, Spotify…).
    readonly property var player: {
        const alive = history.filter(p => players.includes(p));
        return alive.find(p => p.isPlaying && hasTrack(p))
            ?? players.find(p => p.isPlaying && hasTrack(p))
            ?? alive.find(p => hasTrack(p))
            ?? players.find(p => p.playbackState === MprisPlaybackState.Paused && hasTrack(p))
            ?? null;
    }

    // Track length from its metadata (µs → s); Quickshell's `length` can keep the previous video's.
    // Chromium/Brave send INT64_MAX for live streams: over a week counts as "no length".
    function trackLength(p) {
        const us = Number(p?.metadata?.["mpris:length"] ?? 0);
        return us > 0 && us < 7 * 86400 * 1e6 ? us / 1e6 : 0;
    }
    // Live stream: no length (Twitch/Kick) or a length that grows with the clock
    // (YouTube live reports the window already broadcast).
    function isLive(p) {
        if (!p || p.playbackState === MprisPlaybackState.Stopped || !hasTrack(p)) return false;
        return trackLength(p) === 0 || growing.some(g => g.player === p && g.title === p.trackTitle);
    }
    // `var`: on reload the old engine re-evaluates it half torn down ("Unable to assign [undefined] to bool")
    readonly property var live: growing, isLive(player)

    // Live streams with a growing length: measured every few seconds while playing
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

    // Bluetooth headphone buttons: `shellctl bt-player` registers a single player with BlueZ with this one's state
    // (without it, headphones stop sending play/pause after the first press) and returns what they asked for
    readonly property string btState: !player ? "Stopped\t\t"
        : `${player.isPlaying ? "Playing" : "Paused"}\t${(player.trackTitle ?? "").replace(/[\t\n]/g, " ")}\t${(player.trackArtist ?? "").replace(/[\t\n]/g, " ")}`
    onBtStateChanged: if (btPlayer.running) btPlayer.write(btState + "\n")
    Process {
        id: btPlayer
        running: true
        command: [Paths.shellctl, "bt-player"]
        stdinEnabled: true
        onStarted: write(root.btState + "\n")
        stdout: SplitParser { onRead: line => {
            if (line === "playPause") root.player?.togglePlaying();
            else if (line === "next") root.player?.next();
            else if (line === "previous") root.player?.previous();
        } }
        // If it dies (e.g. no Bluetooth), retry once a minute
        onExited: btRetry.start()
    }
    Timer { id: btRetry; interval: 60000; onTriggered: btPlayer.running = true }

    IpcHandler {
        target: "mpris"
        function playPause(): void { root.player?.togglePlaying(); }
        function previous(): void { root.player?.previous(); }
        function next(): void { root.player?.next(); }
        // Diagnostics: qs ipc -p ~/.config/quickshell/shell call mpris dump
        function dump(): string {
            return root.players.map(p => [p === root.player ? "*" : " ", p.dbusName, p.isPlaying ? "playing" : "paused",
                p.trackTitle, `${Math.round(p.position)}/${Math.round(root.trackLength(p))}s`].join(" | ")).join("\n");
        }
    }
}
