pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.common

// Salida y entrada por defecto, y las apps que están sonando.
Singleton {
    id: root
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool sinkMuted: sink?.audio?.muted ?? false
    readonly property bool sourceMuted: source?.audio?.muted ?? false
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property real micVolume: source?.audio?.volume ?? 0
    // Streams de reproducción de apps (no dispositivos)
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.audio && !n.isSink)

    readonly property real maxVolume: Config.options.sound.overAmplify ? 1.5 : 1
    function setVolume(v) { if (sink?.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(maxVolume, v)); } }
    function setMicVolume(v) { if (source?.audio) { source.audio.muted = false; source.audio.volume = Math.max(0, Math.min(1, v)); } }
    function toggleMute() { if (sink?.audio) sink.audio.muted = !sink.audio.muted; }
    function toggleMicMute() { if (source?.audio) source.audio.muted = !source.audio.muted; }
    function streamName(n) { return n.properties["application.name"] || n.description || n.name; }
    function streamIcon(n) { return n.properties["application.icon-name"] || n.properties["application.process.binary"] || streamName(n); }

    PwObjectTracker { objects: [root.sink, root.source, ...root.streams] }

    // Volumen por dispositivo (Settings → Sound): se guarda un momento después de cambiarlo y se
    // recupera cuando esa salida vuelve a ser la de por defecto
    readonly property var cfg: Config.options.sound
    readonly property string sinkName: sink?.name ?? ""
    onSinkNameChanged: restoreLater.restart()
    Timer {
        id: restoreLater
        interval: 300
        onTriggered: {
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
