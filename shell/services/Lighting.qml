pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Luces RGB (Settings → Lighting) con scripts/lighting/lighting.py: OpenLinkHub para Corsair (único servicio
// que queda corriendo) y OpenRGB para la placa y la RAM (aplica y termina). Con "Lights" apagado no corre nada.
Singleton {
    id: root
    readonly property var cfg: Config.options.lighting
    readonly property string script: Paths.scripts + "/lighting/lighting.py"
    // Estado de lighting.py status: { olh: { installed, active, memory, cpu, hubs }, openrgb, i2c, polkit }
    property var status: null
    property int watchers: 0            // la página abierta pide estado cada 3 s
    readonly property var hubs: status?.olh?.hubs ?? []
    readonly property var members: hubs.reduce((all, h) => all.concat(h.members.map(m => Object.assign({ serial: h.serial }, m))), [])
    readonly property var wallpaper: [String(Theme.primary), String(Theme.secondary), String(Theme.tertiary)]

    function look(key) {
        const d = cfg.devices[key] ?? {};
        return d.follow === false ? { fx: d.fx ?? "static", color: d.color ?? "#ffffff" } : { fx: cfg.scene.fx, color: cfg.scene.color };
    }
    function setDevice(key, changes) {
        const all = Object.assign({}, cfg.devices);
        all[key] = Object.assign({ follow: true, fx: "static", color: "#ffffff" }, all[key] ?? {}, changes);
        cfg.devices = all;
        apply();
    }
    function payload() {
        return JSON.stringify({ enabled: cfg.enabled, wallpaper,
            scene: { fx: cfg.scene.fx, color: cfg.scene.color, brightness: cfg.scene.brightness, speed: cfg.scene.speed },
            devices: cfg.devices, lcd: { mode: cfg.lcd.mode, rotation: cfg.lcd.rotation, brightness: cfg.lcd.brightness } });
    }

    // Una orden a la vez; si llega otra mientras corre, queda la última
    property var pending: null
    function run(args) {
        if (worker.running) { pending = args; return; }
        worker.command = ["python3", script, ...args];
        worker.running = true;
    }
    Process {
        id: worker
        onExited: {
            if (root.pending) { const next = root.pending; root.pending = null; root.run(next); }
            else root.refresh();
        }
    }
    // Cambios seguidos (un slider) se juntan en una sola aplicación
    function apply() { if (cfg.enabled) applyTimer.restart(); }
    Timer { id: applyTimer; interval: 400; onTriggered: root.run(["apply", root.payload()]) }

    function setEnabled(on) {
        cfg.enabled = on;
        run(["power", on ? "on" : "off", payload()]);
    }
    function identify(serial, channel) { run(["identify", serial, String(channel)]); }
    function setLcdImage(serial, channel, path) {
        cfg.lcd.image = path;
        cfg.lcd.mode = "image";
        run(["lcd-image", serial, String(channel), path]);
    }
    function rescan() { run(["rescan"]); }

    function refresh() { if (!statusProc.running) statusProc.running = true; }
    Process {
        id: statusProc
        command: ["python3", root.script, "status"]
        stdout: StdioCollector { onStreamFinished: { try { root.status = JSON.parse(text); } catch (e) {} } }
    }
    Timer { interval: 3000; repeat: true; running: root.watchers > 0; triggeredOnStart: true; onTriggered: root.refresh() }

    // Al iniciar la sesión (shell.qml): si estaba prendido, prende OpenLinkHub y aplica; si no, no hace nada.
    // Espera a que Config termine de cargar
    function boot() { bootTimer.start(); }
    Timer { id: bootTimer; interval: 4000; onTriggered: if (root.cfg.enabled) root.run(["power", "on", root.payload()]) }
    // Cambió el fondo: lo que sigue sus colores se vuelve a aplicar
    onWallpaperChanged: if (cfg.scene.fx === "wallpaper" || ["link", "board", "ram"].some(k => look(k).fx === "wallpaper")) apply()
}
