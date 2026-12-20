pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Cámaras USB: quién las usa (aviso en la barra y notificación), apagarlas sin contraseña e historial.
// El estado lo manda `shellctl camera watch` (tools/shellctl/src/camera.rs) cada vez que cambia.
// Historial y usos en curso: ~/.local/state/shell/camera.json.
Singleton {
    id: root
    readonly property var opts: Config.options.camera
    property var cameras: []
    // Usos en curso (con nombre, desde cuándo y si es del sistema), de todas las cámaras
    readonly property var users: Object.values(adapter.active)
    readonly property bool inUse: users.length > 0
    readonly property bool systemUse: users.some(u => u.system)
    readonly property var history: adapter.history
    property string error: ""
    property bool ready: false

    function appName(u) {
        if (u.shell) return "Shell";
        if (u.system) return "Unknown system process";
        const entry = DesktopEntries.heuristicLookup(u.name);
        if (entry?.name) return entry.name;
        return u.name.charAt(0).toUpperCase() + u.name.slice(1);
    }
    function keyOf(cam, u) { return `${cam.id}|${u.system ? "system" : u.pid + ":" + u.name}`; }

    function update(state) {
        cameras = state.cameras;
        const now = Date.now();
        const active = Object.assign({}, adapter.active);
        const seen = {};
        for (const cam of cameras) {
            for (const u of cam.users) {
                const key = keyOf(cam, u);
                seen[key] = true;
                if (active[key]) continue;
                active[key] = { app: appName(u), pid: u.pid, system: u.system, shell: !!u.shell, cam: cam.id, camera: cam.name, start: now };
                // Al recargar el shell no se repite el aviso de lo que ya estaba en uso
                if (ready && opts.notify && !u.shell) notifyStart(active[key]);
            }
        }
        const ended = Object.keys(active).filter(k => !seen[k]);
        if (ended.length) {
            const done = ended.map(k => Object.assign({ end: now }, active[k]));
            for (const k of ended) delete active[k];
            adapter.history = done.concat(Array.from(adapter.history));
        }
        prune();
        adapter.active = active;
        ready = true;
        reapplyOff();
        applyCameraSettings(false);
    }

    // Historial: lo que se puede mostrar (hasta 15) y de los últimos 7 días
    readonly property int keepDays: 7
    function prune() {
        const since = Date.now() - keepDays * 86400000;
        const kept = Array.from(adapter.history).filter(h => h.end >= since).slice(0, 15);
        if (kept.length !== adapter.history.length) adapter.history = kept;
    }
    Timer { running: true; repeat: true; interval: 3600000; onTriggered: root.prune() }

    function notifyStart(u) {
        if (u.system) Quickshell.execDetached(["notify-send", "-a", "Camera", "-u", "critical", "-i", "camera-video",
            "Camera turned on by a system process", "Not an app you opened. Turn it off in Settings → Camera."]);
        else Quickshell.execDetached(["notify-send", "-a", "Camera", "-i", "camera-video", "Camera turned on", `${u.app} is using the camera`]);
    }

    // Las apagadas siguen apagadas: al iniciar sesión y al reconectarlas aparecen prendidas y se vuelven a apagar
    property var tried: ({})
    // También si la lista cambia desde afuera (otro equipo, config editado a mano)
    Connections { target: root.opts; function onDisabledChanged() { root.tried = {}; root.reapplyOff(); } }
    function reapplyOff() {
        for (const cam of cameras) {
            if (cam.enabled && Array.from(opts.disabled).includes(cam.key) && !tried[cam.id]) {
                tried[cam.id] = true;
                run(cam.id, false);
            } else if (!cam.enabled) delete tried[cam.id];
        }
    }

    // fps fijos y HDR: la cámara vuelve a sus valores guardados al reconectarse, así que se aplican cada vez que
    // aparece (arranque, reconexión, prenderla) y al cambiar el ajuste. El HDR siempre (Synapse puede dejarlo prendido);
    // la cámara lo toma al empezar a transmitir, no a mitad (la prueba de Settings se reinicia al cambiarlo).
    property var appliedTo: ({})
    function applyCameraSettings(force) {
        for (const cam of cameras) {
            const sig = cam.devnum + ":" + cam.nodes.join(",");
            if (!cam.enabled || !sig || (!force && appliedTo[cam.id] === sig)) continue;
            appliedTo[cam.id] = sig;
            if (force || opts.steadyFps) Quickshell.execDetached([Paths.shellctl, "camera", "steady-fps", cam.id, opts.steadyFps ? "on" : "off"]);
            if (cam.hdr) Quickshell.execDetached([Paths.shellctl, "camera", "hdr", cam.id, opts.hdr ? "on" : "off"]);
        }
    }
    Connections {
        target: root.opts
        function onSteadyFpsChanged() { root.applyCameraSettings(true); }
        function onHdrChanged() { root.applyCameraSettings(true); }
    }

    function setEnabled(cam, on) {
        const list = Array.from(opts.disabled).filter(k => k !== cam.key);
        opts.disabled = on ? list : list.concat([cam.key]);
        error = "";
        run(cam.id, on);
    }
    function run(id, on) {
        const p = setter.createObject(root, { camId: id, on: on, command: [Paths.shellctl, "camera", "set", id, on ? "on" : "off"] });
        p.running = true;
    }
    Component {
        id: setter
        Process {
            property string camId
            property bool on
            stderr: StdioCollector { id: err }
            onExited: code => {
                if (code !== 0) {
                    root.error = /udev/.test(err.text)
                        ? "Needs a one-time setup: run “setup post --only hwfix” in a terminal"
                        : err.text.trim().replace(/^shellctl: /, "");
                    // No se pudo apagar: no queda marcada como apagada (se vería prendida pero "recordada" apagada)
                    const cam = root.cameras.find(c => c.id === camId);
                    if (!on && cam) root.opts.disabled = Array.from(root.opts.disabled).filter(k => k !== cam.key);
                }
                destroy();
            }
        }
    }

    Process {
        id: watcher
        running: true
        command: [Paths.shellctl, "camera", "watch"]
        stdout: SplitParser {
            onRead: data => { try { root.update(JSON.parse(data)); } catch (e) { console.warn("camera:", e); } }
        }
        // Si se cae (p. ej. shellctl recompilado), vuelve a arrancar
        onExited: restart.start()
    }
    Timer { id: restart; interval: 3000; onTriggered: watcher.running = true }

    Process { running: true; command: ["mkdir", "-p", Paths.shellState] }
    FileView {
        path: Paths.shellState + "/camera.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.prune()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: adapter
            property var active: ({})
            property var history: []
        }
    }
}
