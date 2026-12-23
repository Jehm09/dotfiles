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

    // Un color es un hex fijo o "wp:0|1|2" (primario/secundario/terciario del fondo: cambia con el fondo)
    function resolve(c) { return String(c).startsWith("wp:") ? (wallpaper[Number(c.slice(3))] ?? wallpaper[0]) : c; }
    function look(key) {
        const d = cfg.devices[key] ?? {};
        if (alertLook) return alertLook;
        return d.follow === false ? { fx: d.fx ?? "static", color: resolve(d.color ?? "#ffffff"), color2: "", stops: [] } : sceneLook();
    }
    function sceneLook() {
        return alertLook ?? { fx: cfg.scene.fx, color: resolve(cfg.scene.color), color2: cfg.scene.color2 ? resolve(cfg.scene.color2) : "",
            stops: Array.from(cfg.scene.stops ?? []).map(c => resolve(c)) };
    }
    function setDevice(key, changes) {
        const all = Object.assign({}, cfg.devices);
        all[key] = Object.assign({ follow: true, fx: "static", color: "#ffffff" }, all[key] ?? {}, changes);
        cfg.devices = all;
        apply();
    }
    // Alerta de temperatura activa (Thermal): todo muestra este look hasta que se enfríe
    property var alertLook: null
    onAlertLookChanged: if (cfg.enabled) run(["apply", payload()])
    function payload() {
        const scene = sceneLook();
        return JSON.stringify({ enabled: cfg.enabled, wallpaper,
            scene: Object.assign({}, scene, { brightness: alertLook ? Math.max(60, cfg.scene.brightness) : cfg.scene.brightness, speed: alertLook ? 70 : cfg.scene.speed }),
            devices: alertLook ? {} : Object.keys(cfg.devices).reduce((all, k) => { all[k] = Object.assign({}, cfg.devices[k], { color: resolve(cfg.devices[k].color ?? "#ffffff") }); return all; }, {}),
            layout: cfg.layout,
            fans: cfg.fans, customCurve: cfg.customCurve, lcd: { mode: cfg.lcd.mode, rotation: cfg.lcd.rotation, brightness: cfg.lcd.brightness } });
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
        // lcd-image devuelve { shown }: la copia nueva para la vista previa
        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r?.shown) root.cfg.lcd.shown = r.shown; } catch (e) {} } }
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
    // Aparte de la cola: no espera a que termine de aplicarse la escena
    function identify(serial, channel) { Quickshell.execDetached(["python3", script, "identify", serial, String(channel)]); }
    // crop: { x, y, size, w, h } en píxeles del original; clip: { start, len } en segundos del GIF (null = todo)
    function setLcdImage(serial, channel, path, crop, clip) {
        cfg.lcd.image = path;
        cfg.lcd.crop = crop ?? {};
        cfg.lcd.clip = clip ?? {};
        cfg.lcd.mode = "image";
        run(["lcd-image", serial, String(channel), path, JSON.stringify({ crop: crop ?? null, start: clip?.start ?? 0, len: clip?.len ?? 0 })]);
    }
    function rescan() { run(["rescan"]); }
    // Layout → Find my fans: uno parpadea en blanco y el resto se apaga; endFind vuelve a la escena
    function find(serial, channel) { run(["find", serial, String(channel)]); }
    function endFind() { apply(); }
    function setFans(name) {
        cfg.fans = name;
        if (cfg.enabled && !alertFansOn) run(["fans", name, JSON.stringify(cfg.customCurve)]);
    }
    // Curva propia (Settings → Devices → Custom): se guarda y, si está en uso, se manda a OpenLinkHub
    function setCustomCurve(curve) {
        cfg.customCurve = curve;
        if (cfg.fans === "Custom") setFans("Custom");
    }
    // Balanced, los mínimos de seguridad y las curvas de Quiet/Performance, de lighting.py (una sola fuente).
    // Si OpenLinkHub no estaba al arrancar, faltan Quiet/Performance: loadCurves() lo vuelve a pedir
    property var curves: null
    function loadCurves() { curvesProc.running = true; }
    Process {
        id: curvesProc
        running: true
        command: ["python3", "-B", root.script, "curves"]
        stdout: StdioCollector { onStreamFinished: { try { root.curves = JSON.parse(text); } catch (e) {} } }
    }
    // Alerta de temperatura: ventiladores y bomba al 100% (perfil Max) hasta que se enfríe
    property bool alertFansOn: false
    function alertFans(on) {
        alertFansOn = on;
        if (cfg.enabled) run(["fans", on ? "Max" : cfg.fans, JSON.stringify(cfg.customCurve)]);
    }

    // Lecturas imposibles del hub (los sensores de los ventiladores y el líquido rondan 25–45 °C)
    function impossible(members) { return members.some(m => m.temperature > 100 || m.temperature < -5); }
    readonly property bool sensorError: impossible(members)
    // Mientras las luces estén prendidas se mira la API cada minuto (sin procesos: una petición local). Si las
    // lecturas son imposibles se reinicia OpenLinkHub una vez; si siguen mal, Settings muestra "Sensor error".
    property bool healing: false
    property real healedAt: 0
    function checkSensors() {
        const req = new XMLHttpRequest();
        req.onreadystatechange = () => {
            if (req.readyState !== XMLHttpRequest.DONE || req.status !== 200) return;
            let bad = false;
            try {
                const devices = JSON.parse(req.responseText)?.devices ?? {};
                bad = Object.values(devices).some(d => impossible(Object.values(d?.GetDevice?.devices ?? {})));
                root.readMembers(devices);
            } catch (e) { return; }
            if (!bad) { root.healing = false; return; }
            if (!root.cfg.alerts.fixReadings) return;
            if (Date.now() - root.healedAt < 10 * 60000) return;     // una vez cada 10 min como mucho
            root.healedAt = Date.now();
            root.healing = true;
            console.warn("Lighting: impossible readings from OpenLinkHub, restarting it");
            root.run(["heal", root.payload()]);
        };
        req.open("GET", "http://127.0.0.1:27003/api/devices/");
        req.send();
    }
    // Con alertas de temperatura, cada 2 s (de acá sale el líquido); si no, cada minuto
    Timer { interval: root.cfg.alerts.enabled ? 2000 : 60000; repeat: true; running: root.cfg.enabled; onTriggered: root.checkSensors() }
    onSensorErrorChanged: if (sensorError) checkSensors()

    // Canales del hub (Music) y temperatura del líquido (alertas), de la misma respuesta de la API
    property var linkChannels: []       // [{ serial, channel, leds }]
    property real liquid: NaN
    function readMembers(devices) {
        const out = [];
        let liq = NaN;
        for (const [serial, d] of Object.entries(devices))
            for (const m of Object.values(d?.GetDevice?.devices ?? {})) {
                out.push({ serial, channel: m.channelId, leds: m.AIO ? 44 : 34 });
                if (m.AIO && m.temperature > 0) liq = m.temperature;
            }
        linkChannels = out;
        liquid = impossible([{ temperature: liq }]) ? NaN : liq;
    }

    // Music: los ventiladores laten con lo que suena (graves de cava). Solo corre con algo sonando; en silencio
    // quedan tenues en el color 1 (lo deja lighting.py) y no se manda nada
    readonly property bool musicOn: cfg.enabled && !alertLook && look("link").fx === "music"
    onMusicOnChanged: { Cava.hold("lighting", musicOn, false); if (musicOn) checkSensors(); }
    Component.onCompleted: if (musicOn) Cava.hold("lighting", true, false)
    property real musicLevel: 0
    property bool musicIdle: true
    Timer { interval: 66; repeat: true; running: root.musicOn; onTriggered: root.musicFrame() }
    function musicFrame() {
        const v = Cava.values;
        let bass = 0;
        for (let i = 0; i < Math.min(8, v.length); i++) bass += v[i] / 8;
        musicLevel = Math.max(bass, musicLevel * 0.82);         // sube al golpe y baja suave
        if (musicLevel < 0.02) { if (musicIdle) return; musicLevel = 0; musicIdle = true; }
        else musicIdle = false;
        const lk = look("link"), a = Qt.color(lk.color), b = Qt.color(lk.color2 || lk.color), f = musicLevel;
        const lin = x => Math.round(Math.pow(Math.max(0, Math.min(1, x)), 2.2) * 255);   // como led() de lighting.py
        const r = lin(a.r * 0.25 + (b.r - a.r * 0.25) * f), g = lin(a.g * 0.25 + (b.g - a.g * 0.25) * f), bl = lin(a.b * 0.25 + (b.b - a.b * 0.25) * f);
        for (const ch of linkChannels) {
            const zones = {};
            for (let i = 0; i < ch.leds; i++) zones[i] = { red: r, green: g, blue: bl };
            const req = new XMLHttpRequest();
            req.open("POST", "http://127.0.0.1:27003/api/color/setLedData");
            req.send(JSON.stringify({ deviceId: ch.serial, channelId: ch.channel, subDeviceId: 0, save: false, colorZones: zones }));
        }
    }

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
    onWallpaperChanged: if (cfg.scene.fx === "wallpaper" || String(cfg.scene.color).startsWith("wp:")
        || ["link", "board", "ram"].some(k => look(k).fx === "wallpaper" || String(cfg.devices[k]?.color).startsWith("wp:"))) apply()
}
