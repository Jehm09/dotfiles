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
    // Apps que suenan. Ojo: en Quickshell un stream de reproducción tiene isSink = true (va hacia un sink);
    // los de grabación (y el medidor del mic del propio shell) tienen false. Los effect_* son nuestros filtros.
    // Los sonidos del shell (pw-play, rol Notification) duran un instante: en el mixer aparecían y desaparecían
    // con cada tick; van como una fila fija "System sounds" en Settings → Sound
    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.audio && n.isSink && !(n.name ?? "").startsWith("effect_") && !isSystemSound(n))
    function isSystemSound(n) {
        const p = n.properties ?? {};
        return p["application.name"] === "System sounds" || p["application.name"] === "pw-play" || p["media.role"] === "Notification"
            || ["shell-system-sound", "pw-play"].includes(n.name ?? "");
    }

    readonly property real maxVolume: Config.options.sound.overAmplify ? 1.5 : 1
    // Al apagar la sobreamplificación, lo que estaba por encima de 100 % baja a 100 %
    onMaxVolumeChanged: if (sink?.audio && sink.audio.volume > maxVolume) sink.audio.volume = maxVolume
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
    // Bluetooth: volumen fijo con el que arranca cada salida al conectarse (Settings → Bluetooth). Es el mismo
    // dato del shell viejo (audio.bluetoothDefaultVolumes de su config). El nodo es bluez_output.AA_BB_….N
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
    // Cada conexión crea un nodo nuevo: el volumen fijo va solo la primera vez que se ve (y no al arrancar el shell)
    property var seenSinkIds: ({})
    property bool startupSettle: true

    // Audífonos Bluetooth: al conectarse pasan a ser la salida. WirePlumber vuelve siempre a la última elegida
    // (el AUX), así que sin esto seguían sonando por ahí; al desconectarlos regresa sola a la anterior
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
    // Los que ya estaban conectados al arrancar el shell no cambian la salida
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
