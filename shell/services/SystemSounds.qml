pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import qs.common

// Sonidos del shell (Settings → Sound → System sounds, mockup 22·C). Suenan con pw-play en un stream propio
// "System sounds" (rol Notification), con su volumen aparte de la música. Tema: cualquiera instalado en
// /usr/share/sounds o ~/.local/share/sounds; si al elegido le falta un sonido, se usa el de los demás.
Singleton {
    id: root
    readonly property var cfg: Config.options.sound.system

    // Eventos en el orden y los grupos de la página. names: sonidos del tema a probar, en orden
    readonly property var events: [
        { key: "notification", group: "Notifications", icon: "notifications", title: "Notifications", sub: "Messages and app alerts", names: ["message-new-instant", "message", "dialog-information"] },
        { key: "urgent", group: "Notifications", icon: "priority_high", title: "Urgent notifications", sub: "Critical alerts; also in Do not disturb", names: ["dialog-warning", "message-attention", "dialog-information"] },
        { key: "device", group: "Devices and network", icon: "usb", title: "Device connected / disconnected", sub: "USB and Bluetooth: receivers, phone, headphones…", names: ["device-added"], off: ["device-removed"], labels: ["Connected", "Disconnected"] },
        { key: "network", group: "Devices and network", icon: "wifi", title: "Network connected / lost", sub: "Wi-Fi or Ethernet goes up or down", names: ["network-connectivity-established"], off: ["network-connectivity-lost"], labels: ["Connected", "Lost"] },
        { key: "volume", group: "Feedback", icon: "volume_up", title: "Volume change", sub: "A short tick when you change the volume, so you hear the level", names: ["audio-volume-change"] },
        { key: "screenshot", group: "Feedback", icon: "screenshot_region", title: "Screenshot", sub: "Shutter sound when a capture is saved or copied", names: ["screen-capture", "camera-shutter"] },
        { key: "alarm", group: "Feedback", icon: "alarm", title: "Timer and alarm", sub: "When a pomodoro phase ends; also in Do not disturb", names: ["alarm-clock-elapsed", "bell"] },
        { key: "login", group: "Feedback", icon: "login", title: "Session start", sub: "Plays once when you log in", names: ["desktop-login", "service-login", "system-ready"] }
    ]
    readonly property int onCount: events.filter(e => cfg.events[e.key]).length

    // Temas instalados: [{ id, name }] y sus sonidos: files[tema][nombre] = ruta (stereo/ y sus subcarpetas, como
    // las de COSMIC). Orden de búsqueda: el elegido, freedesktop, ocean y el resto
    property var installed: []
    property var files: ({})
    readonly property var themeOrder: {
        const ids = installed.map(t => t.id);
        return [...new Set([cfg.theme, "freedesktop", "ocean", ...ids])].filter(id => ids.includes(id));
    }
    function themeName(id) { return installed.find(t => t.id === id)?.name ?? id; }
    function rescan() { scan.running = true; }
    Process {
        id: scan
        running: true
        command: ["sh", "-c", 'for d in "${XDG_DATA_HOME:-$HOME/.local/share}"/sounds/*/ /usr/share/sounds/*/; do [ -d "$d/stereo" ] || continue; t=$(basename "$d"); '
            + 'n=$(sed -n "s/^Name=//p" "$d/index.theme" 2>/dev/null | head -1); echo "T|$t|${n:-$t}"; '
            + 'find -L "$d/stereo" -maxdepth 2 -type f \\( -name "*.oga" -o -name "*.ogg" -o -name "*.wav" \\) -printf "F|$t|%f|%p\\n"; done']
        stdout: StdioCollector { onStreamFinished: {
            const themes = [], seen = new Set(), files = {};
            for (const l of text.split("\n")) {
                const [kind, id, name, path] = l.split("|");
                if (kind === "T" && !seen.has(id)) { seen.add(id); themes.push({ id, name: id === "freedesktop" ? "Freedesktop" : name }); }
                else if (kind === "F") {
                    const sound = name.replace(/\.(oga|ogg|wav)$/, "");
                    files[id] = files[id] ?? {};
                    files[id][sound] = files[id][sound] ?? path;   // ~/.local/share va primero
                }
            }
            root.files = files;
            root.installed = themes;
            if (root.sessionPending) root.runSessionStart();
        } }
    }

    // Archivo de un sonido: el primero de `names` que tenga el tema elegido; si no tiene ninguno, el siguiente tema.
    // { theme, name, path } o null si no lo trae ningún tema
    function resolve(names) {
        for (const t of themeOrder)
            for (const n of names)
                if (files[t]?.[n]) return { theme: t, name: n, path: files[t][n] };
        return null;
    }
    function namesOf(key, off) { const e = events.find(e => e.key === key); return e ? (off && e.off ? e.off : e.names) : []; }
    function source(key, off) { return resolve(namesOf(key, off)); }
    // Cuántos sonidos (eventos y sus variantes) trae el tema elegido, de cuántos
    // (las listas QML no tienen flatMap)
    readonly property var slots: {
        const out = [];
        for (const e of events) { out.push([e.key, false]); if (e.off) out.push([e.key, true]); }
        return out;
    }
    readonly property var coverage: ({ own: slots.filter(([k, o]) => source(k, o)?.theme === cfg.theme).length, total: slots.length })

    // Sonido de un evento (off = la variante de "desconectado"/"perdido"), si está prendido
    function play(key, off) {
        if (!cfg.enabled || !cfg.events[key]) return;
        playNames(namesOf(key, off), key);
    }
    function command(path, label) {
        return ["pw-play", "--media-role", "Notification", "--volume", String(cfg.volume),
            "-P", `{ node.name = shell-system-sound, application.name = "System sounds", media.name = "${label}" }`, path];
    }
    function playNames(names, label) { const f = resolve(names); if (f) playFile(f.path, label); }
    // Sonido que trae una notificación (pista sound-file / sound-name)
    function playFile(path, label) { Quickshell.execDetached(command(path, label ?? "Notification")); }

    // ▶ de Settings: suena aunque el evento o todos estén apagados. `previewing` = lo que suena ("device", "device-off");
    // otro clic en el mismo lo corta
    property string previewing: ""
    property var next: null                  // { id, command } que arranca cuando termine el que suena
    // force: suena de nuevo aunque sea el mismo (muestra al cambiar volumen o tema)
    function preview(key, off, force) {
        const id = key + (off ? "-off" : "");
        const f = source(key, off);
        if (!f) return;
        next = previewing === id && !force ? null : { id, command: command(f.path, key) };
        if (previewProc.running) previewProc.running = false;
        else startNext();
    }
    function startNext() {
        const n = next;
        next = null;
        previewing = n ? n.id : "";
        if (n) { previewProc.command = n.command; previewProc.running = true; }
    }
    function stopPreview() { next = null; previewProc.running = false; }
    Process { id: previewProc; onExited: root.startNext() }

    // Inicio de sesión: una sola vez por sesión (la marca vive en XDG_RUNTIME_DIR, que se borra al salir);
    // recargar el shell no lo repite
    // Se llama al arrancar el shell, antes de que termine el escaneo de temas: espera a que estén los archivos
    property bool sessionPending: false
    function sessionStart() { sessionPending = true; if (installed.length > 0) runSessionStart(); }
    function runSessionStart() {
        sessionPending = false;
        const f = source("login");
        Quickshell.execDetached(["sh", "-c", 'f="${XDG_RUNTIME_DIR:-/tmp}/shell-session-sound"; [ -e "$f" ] && exit; : > "$f"; [ "$1" = 1 ] || exit; shift; exec "$@"',
            "_", cfg.enabled && cfg.events.login && f ? "1" : "0", ...(f ? command(f.path, "login") : [])]);
    }

    // ---------- eventos que se escuchan acá ----------
    // Los primeros segundos no suena nada: al arrancar el shell todo "cambia" (red, volumen, Bluetooth)
    property bool ready: false
    Timer { running: true; interval: 5000; onTriggered: { root.wasOnline = root.online; root.ready = true; } }

    // Red: con o sin conexión (Wi-Fi o cable). Se espera un poco: al cambiar de red se cae y vuelve enseguida
    readonly property bool online: Networking.devices.values.some(d => d.connected && (d.type === DeviceType.Wired || d.type === DeviceType.Wifi))
    property bool wasOnline: false
    onOnlineChanged: if (ready) netSettle.restart()
    Timer { id: netSettle; interval: 2000; onTriggered: if (root.online !== root.wasOnline) { root.wasOnline = root.online; root.play("network", !root.online); } }

    // Dispositivos Bluetooth (los USB los avisa UsbDevices)
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() { if (root.ready) root.play("device", !modelData.connected); }
        }
    }

    // Tick de volumen: uno al terminar de cambiarlo (arrastrando o con la rueda no se repite). Al cambiar de salida su volumen
    // guardado no cuenta como cambio
    property real sinkChangedAt: 0
    readonly property var sink: Audio.sink
    onSinkChanged: sinkChangedAt = Date.now()
    Connections {
        target: Audio
        function onVolumeChanged() {
            if (!root.ready || Date.now() - root.sinkChangedAt <= 1500) return;
            // Suena al primer paso, sin esperar; los pasos seguidos (rueda, tecla mantenida) dan uno más al parar, con el nivel final
            if (volumeTick.running) volumeTick.again = true;
            else root.volumeSound();
            volumeTick.restart();
        }
    }
    function volumeSound() {
        const f = cfg.enabled && cfg.events.volume ? source("volume") : null;
        if (f) Quickshell.execDetached(command(f.path, "volume"));
    }
    Timer { id: volumeTick; property bool again: false; interval: 250; onTriggered: { if (again) root.volumeSound(); again = false; } }
}
