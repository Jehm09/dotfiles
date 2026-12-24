pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.common

// Default output and input, and the apps that are playing.
Singleton {
    id: root
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool sinkMuted: sink?.audio?.muted ?? false
    readonly property bool sourceMuted: source?.audio?.muted ?? false
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property real micVolume: source?.audio?.volume ?? 0
    // Apps playing sound (streams, not devices). Note: in Quickshell a playback stream has isSink = true (it goes to a sink);
    // capture streams (and the shell's own mic meter) have false. effect_* are our filters.
    // Shell sounds (pw-play, Notification role) last an instant: in the mixer they popped in and out
    // on every tick; they show as a fixed "System sounds" row in Settings → Sound
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.audio && n.isSink && !(n.name ?? "").startsWith("effect_") && !isSystemSound(n))
    function isSystemSound(n) {
        const p = n.properties ?? {};
        return p["application.name"] === "System sounds" || p["application.name"] === "pw-play" || p["media.role"] === "Notification"
            || ["shell-system-sound", "pw-play"].includes(n.name ?? "");
    }

    readonly property real maxVolume: Config.options.sound.overAmplify ? 1.5 : 1
    // When overamplification is turned off, anything above 100 % drops to 100 %
    onMaxVolumeChanged: if (sink?.audio && sink.audio.volume > maxVolume) sink.audio.volume = maxVolume
    function setVolume(v) { if (sink?.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(maxVolume, v)); } }
    function setMicVolume(v) { if (source?.audio) { source.audio.muted = false; source.audio.volume = Math.max(0, Math.min(1, v)); } }
    function toggleMute() { if (sink?.audio) sink.audio.muted = !sink.audio.muted; }
    function toggleMicMute() { if (source?.audio) source.audio.muted = !source.audio.muted; }
    function streamName(n) { return n.properties["application.name"] || n.description || n.name; }
    function streamIcon(n) { return n.properties["application.icon-name"] || n.properties["application.process.binary"] || streamName(n); }

    PwObjectTracker { objects: [root.sink, root.source, ...root.streams] }

    // Per-device volume (Settings → Sound): saved a moment after it changes and
    // restored when that output becomes the default again
    readonly property var cfg: Config.options.sound
    readonly property string sinkName: sink?.name ?? ""
    onSinkNameChanged: restoreLater.restart()
    // Bluetooth: fixed volume each output starts with when it connects (Settings → Bluetooth).
    // The node is bluez_output.AA_BB_….N
    function bluetoothAddress(node) {
        const m = /^bluez_output\.([0-9A-Fa-f]{2}(?:_[0-9A-Fa-f]{2}){5})/.exec(node?.name ?? "");
        return m ? m[1].replace(/_/g, ":").toUpperCase() : "";
    }
    function bluetoothDefaultVolume(address) {
        return (IiConfig.data?.audio?.bluetoothDefaultVolumes ?? []).find(e => e.address === address)?.volume ?? -1;
    }
    function setBluetoothDefaultVolume(address, volume) {
        const others = (IiConfig.data?.audio?.bluetoothDefaultVolumes ?? []).filter(e => e.address !== address);
        IiConfig.write(".audio.bluetoothDefaultVolumes", volume < 0 ? others : [...others, { address, volume }]);
    }
    // Every connection creates a new node: the fixed volume only applies the first time it's seen (not at shell startup)
    property var seenSinkIds: ({})
    property bool startupSettle: true

    // Bluetooth headphones become the output when they connect. WirePlumber always goes back to the last chosen one
    // (the AUX), so without this they kept playing there; on disconnect it falls back to the previous one by itself
    readonly property var bluetoothSinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && (n.name ?? "").startsWith("bluez_output."))
    property var bluetoothSeen: ({})
    property bool bluetoothReady: false
    onBluetoothSinksChanged: {
        const now = {};
        bluetoothSinks.forEach(n => now[n.id] = true);
        const fresh = bluetoothSinks.filter(n => !bluetoothSeen[n.id]);
        bluetoothSeen = now;
        if (bluetoothReady && fresh.length) Pipewire.preferredDefaultAudioSink = fresh[fresh.length - 1];
    }
    // Those already connected at shell startup don't change the output
    Timer { running: true; interval: 3000; onTriggered: root.bluetoothReady = true }

    Timer {
        id: restoreLater
        interval: 300
        onTriggered: {
            if (root.startupSettle) {
                root.startupSettle = false;
                Pipewire.nodes.values.filter(n => n.isSink && !n.isStream).forEach(n => root.seenSinkIds[n.id] = true);
            }
            if (root.sink && !root.seenSinkIds[root.sink.id]) {
                root.seenSinkIds[root.sink.id] = true;
                const fixed = root.bluetoothDefaultVolume(root.bluetoothAddress(root.sink));
                if (fixed >= 0 && root.sink.audio) { root.sink.audio.volume = fixed; return; }
            }
            const saved = root.cfg.deviceVolumes?.[root.sinkName];
            if (root.cfg.perDeviceVolume && saved !== undefined && root.sink?.audio) root.sink.audio.volume = saved;
        }
    }
    Timer {
        id: saveLater
        interval: 1000
        onTriggered: {
            if (!root.cfg.perDeviceVolume || !root.sinkName || restoreLater.running) return;
            const v = Math.round(root.volume * 100) / 100;
            if (root.cfg.deviceVolumes?.[root.sinkName] !== v)
                root.cfg.deviceVolumes = Object.assign({}, root.cfg.deviceVolumes, { [root.sinkName]: v });
        }
    }
    onVolumeChanged: if (cfg.perDeviceVolume) saveLater.restart()
}
