pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Escribe las animaciones elegidas en Settings como Lua de Hyprland y las aplica al momento con
// `hyprctl eval`. El mismo archivo lo carga hyprland.lua al arrancar, así quedan guardadas.
// Se escribe al cambiar algo desde Settings (apply()); al arrancar, si falta o no coincide con la config.
Singleton {
    id: root
    readonly property string file: Paths.shellState + "/hypr-animations.lua"
    readonly property var a: Config.options.animations

    // Curvas con nombre (las mismas que end-4) y multiplicador de cada preset sobre las duraciones base
    readonly property var curves: ({
        emphasizedDecel: [0.05, 0.7, 0.1, 1], expressiveDefaultSpatial: [0.38, 1.21, 0.22, 1],
        standardDecel: [0.2, 0, 0, 1], linear: [0, 0, 1, 1]
    })
    readonly property var base: ({ windowsInMs: 300, windowsOutMs: 200, windowsMoveMs: 300, workspacesMs: 700 })
    readonly property var presets: ({ calm: 1.4, default: 1, snappy: 0.65 })

    // Un preset reescribe las duraciones (cada valor sigue editable); "off" apaga las animaciones
    function applyPreset(name) {
        a.preset = name;
        a.enabled = name !== "off";
        const k = presets[name];
        if (k) for (const key in base) a[key] = Math.round(base[key] * k / 10) * 10;
    }

    // Valores de fábrica (los mismos que Config.qml → animations); Settings → Animations → Reset
    readonly property var defaults: ({ enabled: true, preset: "default", windowsIn: "popin", windowsInMs: 300, windowsOut: "popin",
        windowsOutMs: 200, windowsMove: "slide", windowsMoveMs: 300, workspaces: "slide", workspacesMs: 700, scratchpad: "top",
        curve: "emphasizedDecel", curvePoints: [0.05, 0.7, 0.1, 1], dimInactive: true, dimStrength: 0.05, panelsSpeed: 100, reduceMotion: false })
    function reset() { for (const key in defaults) a[key] = defaults[key]; }

    // Hyprland mide la velocidad en décimas de segundo
    function sp(ms) { return Math.max(0.1, Math.round(ms / 10) / 10); }
    function anim(leaf, ms, curve, style, enabled) {
        return `hl.animation({ leaf = "${leaf}", enabled = ${enabled ?? true}, speed = ${sp(ms)}, bezier = "${curve}"${style ? `, style = "${style}"` : ""} })`;
    }

    function lua() {
        const p = a.curvePoints;
        const c = "shellCurve";
        // Con rebote al salir se ve raro: el cierre usa una aceleración simple
        const out = p[1] > 1 || p[3] > 1 ? "emphasizedAccel" : c;
        const winStyle = s => s === "slide" ? "slide" : s === "fade" ? "" : "popin 80%";
        const ws = ({ slide: "slide", slidevert: "slidevert", fade: "fade", slidefade: "slidefade 20%", slidefadevert: "slidefadevert 20%" })[a.workspaces] ?? "slide";
        return [
            "-- Generado por Settings → Animations del shell. No editar a mano.",
            `hl.curve("linear", { type = "bezier", points = {{0, 0}, {1, 1}} })`,
            `hl.curve("${c}", { type = "bezier", points = {{${p[0]}, ${p[1]}}, {${p[2]}, ${p[3]}}} })`,
            `hl.config({ animations = { enabled = ${a.enabled} }, decoration = { dim_inactive = ${a.dimInactive}, dim_strength = ${a.dimStrength} } })`,
            anim("windowsIn", a.windowsInMs, c, winStyle(a.windowsIn), a.windowsIn !== "fade"),
            anim("windowsOut", a.windowsOutMs, out, a.windowsOut === "popin" ? "popin 90%" : winStyle(a.windowsOut), a.windowsOut !== "fade"),
            anim("fadeIn", a.windowsInMs, c),
            anim("fadeOut", a.windowsOutMs, out),
            anim("windowsMove", a.windowsMoveMs, c, "slide", a.windowsMove !== "off"),
            anim("workspaces", a.workspacesMs, c, ws),
            anim("specialWorkspaceIn", a.workspacesMs * 0.4, c, a.scratchpad === "fade" ? "fade" : "slidevert"),
            anim("layersIn", 270, c, "popin 93%"),
            ""
        ].join("\n");
    }

    function apply() {
        const code = lua();
        file_.setText(code);
        // Sin los comentarios: si el código empieza con "--", hyprctl lo toma como una opción y no aplica nada
        Quickshell.execDetached(["hyprctl", "eval", code.replace(/^--.*\n/gm, "")]);
    }

    FileView { id: file_; path: root.file; preload: false }

    // Equipo recién instalado (sin el archivo Hyprland usaría las animaciones de base) o config cambiada por fuera
    // de Settings (otra base, copiada de otro equipo): el archivo se rehace si no es lo que dice la config
    function ensure() { if (Config.ready) current.running = true; else waitConfig.enabled = true; }
    Connections { id: waitConfig; enabled: false; target: Config; function onReadyChanged() { waitConfig.enabled = false; current.running = true; } }
    // Si falta, cat no imprime nada: tampoco coincide y se escribe
    Process {
        id: current
        command: ["cat", root.file]
        stdout: StdioCollector { onStreamFinished: if (text !== root.lua()) root.apply() }
    }

    IpcHandler {
        target: "animations"
        // Para revisar el Lua que se generaría, sin aplicarlo
        function preview(): string { return root.lua(); }
    }
}
