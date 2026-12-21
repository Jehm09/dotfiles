pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common

// Acciones de los botones rápidos que no tienen servicio propio: modo oscuro, modo juego y
// reconocer música. Usan los mismos scripts que el shell actual.
Singleton {
    id: root

    // Botones chicos que se pueden poner en el sidebar (Settings → Quick): id, nombre e ícono
    readonly property var catalog: [
        { id: "wifi", name: "Wi-Fi", icon: "wifi" },
        { id: "bluetooth", name: "Bluetooth", icon: "bluetooth" },
        { id: "power", name: "Power profile", icon: "balance" },
        { id: "idle", name: "Keep awake", icon: "coffee" },
        { id: "volume", name: "Sound output", icon: "volume_up" },
        { id: "mic", name: "Microphone", icon: "mic" },
        { id: "darkMode", name: "Dark mode", icon: "dark_mode" },
        { id: "dnd", name: "Do not disturb", icon: "do_not_disturb_on" },
        { id: "recognize", name: "Identify song", icon: "music_note" },
        { id: "nightLight", name: "Night light", icon: "nightlight" },
        { id: "gameMode", name: "Game mode", icon: "sports_esports" },
        { id: "colorPicker", name: "Color picker", icon: "colorize" },
        { id: "screenshot", name: "Screenshot", icon: "screenshot_region" },
        { id: "record", name: "Record screen", icon: "screen_record" }
    ]
    function nameOf(id) { return catalog.find(t => t.id === id)?.name ?? id; }

    // --- modo oscuro: se deduce de la paleta generada ---
    readonly property bool darkMode: Theme.bg.hslLightness < 0.5
    function toggleDarkMode() {
        Quickshell.execDetached([Paths.scripts + "/colors/switchwall.sh", "--mode", darkMode ? "light" : "dark", "--noswitch"]);
    }

    // --- claro/oscuro automático (Settings → Appearance): cambia solo al cruzar el amanecer o el
    // atardecer, así un cambio a mano dura hasta el próximo cruce ---
    readonly property var ap: Config.options.appearance
    readonly property string lightFrom: Weather.sunrise || ap.lightFrom
    readonly property string darkFrom: Weather.sunset || ap.darkFrom
    property bool wantDark: false
    function shouldBeDark() {
        const now = Qt.formatTime(new Date(), "HH:mm");
        return !(now >= lightFrom && now < darkFrom);
    }
    function checkAutoMode(force) {
        if (!ap.autoMode) return;
        const dark = shouldBeDark();
        if (force || dark !== wantDark) { wantDark = dark; if (dark !== darkMode) toggleDarkMode(); }
    }
    Connections { target: root.ap; function onAutoModeChanged() { root.checkAutoMode(true); } }
    Timer { interval: 60000; running: root.ap.autoMode; repeat: true; triggeredOnStart: true
        onTriggered: root.checkAutoMode(false) }
    Component.onCompleted: wantDark = shouldBeDark()

    // --- modo juego: apaga solo lo que cuesta GPU (animaciones, sombras, blur) ---
    property bool gameMode: false
    function toggleGameMode() {
        gameMode = !gameMode;
        const conf = Paths.scripts + "/hyprland/hyprconfigurator.py";
        const args = gameMode
            ? ["--set", "animations:enabled", "0", "--set", "decoration:shadow:enabled", "0", "--set", "decoration:blur:enabled", "0", "--set", "general:allow_tearing", "1"]
            : ["--reset", "animations:enabled", "--reset", "decoration:shadow:enabled", "--reset", "decoration:blur:enabled", "--reset", "general:allow_tearing"];
        Quickshell.execDetached([conf, "--file", Paths.hyprOverrides, ...args]);
    }
    Process {
        running: true
        command: ["hyprctl", "getoption", "animations:enabled", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { root.gameMode = JSON.parse(text).int === 0; } catch (e) {} } }
    }

    // --- luz nocturna (hyprsunset) ---
    property bool nightLight: false
    function toggleNightLight() {
        nightLight = !nightLight;
        Quickshell.execDetached(["bash", "-c", nightLight
            ? `pidof hyprsunset >/dev/null || { hyprsunset & sleep 0.4; }; hyprctl hyprsunset temperature ${Config.options.sidebar.nightLightTemp}`
            : "hyprctl hyprsunset identity"]);
    }

    // --- selector de color (hyprpicker copia el color al portapapeles) ---
    function pickColor() { Quickshell.execDetached(["bash", "-c", "sleep 0.45; hyprpicker -a"]); }

    // --- reconocer música (songrec) ---
    readonly property bool recognizing: songrec.running
    readonly property int recognizeTimeout: IiConfig.data?.musicRecognition?.timeout ?? 16
    // Segundos que faltan para que el script se rinda solo (barra y tooltip del launcher)
    property int recognizeLeft: 0
    property real recognizeStart: 0
    property bool recognizeStopped: false   // parado a mano: sin aviso de "no la reconocí"
    function toggleRecognize() {
        recognizeStopped = songrec.running;
        if (!songrec.running) { recognizeStart = Date.now(); recognizeLeft = recognizeTimeout; }
        songrec.running = !songrec.running;
    }
    Timer {
        interval: 1000; repeat: true; running: root.recognizing
        onTriggered: root.recognizeLeft = Math.max(0, root.recognizeTimeout - Math.round((Date.now() - root.recognizeStart) / 1000))
    }
    Process {
        id: songrec
        // Intervalo y tiempo máximo del config.json compartido (Settings → Interface → Music recognition)
        command: [Paths.scripts + "/media/recognize-music.sh", "-i", String(IiConfig.data?.musicRecognition?.interval ?? 4),
            "-t", String(root.recognizeTimeout), "-s", "monitor"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const t = JSON.parse(text).track;
                    Quickshell.execDetached(["notify-send", "-a", "Music recognition", "-i", "music_note", t.title, t.subtitle]);
                } catch (e) {
                    // Sin coincidencia el script termina sin imprimir nada: antes no avisaba y parecía seguir corriendo
                    if (!root.recognizeStopped)
                        Quickshell.execDetached(["notify-send", "-a", "Music recognition", "-i", "music_off", "Couldn't recognize the song",
                            `Listened for ${root.recognizeTimeout} s. Try again with the music louder.`]);
                }
            }
        }
    }
}
