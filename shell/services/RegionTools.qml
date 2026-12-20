pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common

// Recortes de pantalla con el selector propio (modules/region): captura al portapapeles, texto (OCR),
// Google Lens y grabación. Mismos atajos globales que antes.
//
// Flujo: grim congela cada monitor en un PNG → se muestra el selector encima → al elegir la región
// se recorta ese PNG (así lo que se ve es exactamente lo que se guarda).
Singleton {
    id: root
    property bool active: false
    property string action: "copy"        // copy | ocr | search | record | share
    // Región para compartir pantalla (modules/sharePicker): se avisa en vez de recortar
    signal sharePicked(string output, int x, int y, int w, int h)
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-region"

    function frozen(screenName) { return dir + "/" + screenName + ".png"; }

    function start(kind) {
        if (active) { action = kind; return; }
        action = kind;
        if (kind === "record") { recordingCheck.running = true; return; }
        capture();
    }
    // Desde un panel que se está cerrando (sidebar): esperar a que desaparezca antes de congelar la pantalla
    function startAfterClose(kind) { delayedKind = kind; startDelay.restart(); }
    property string delayedKind: ""
    Timer { id: startDelay; interval: 450; onTriggered: root.start(root.delayedKind) }
    function capture() {
        const names = Quickshell.screens.map(s => s.name);
        grab.command = ["bash", "-c", "mkdir -p \"$1\"; shift; d=\"$1\"; shift; for o in \"$@\"; do grim -o \"$o\" \"$d/$o.png\" & done; wait",
            "_", dir, dir, ...names];
        grab.running = true;
    }
    function cancel() { active = false; cleanup(); }
    // Las capturas congeladas de cada monitor no se quedan en disco
    readonly property var frozenFiles: Quickshell.screens.map(s => frozen(s.name))
    function cleanup() { Quickshell.execDetached(["rm", "-f", ...frozenFiles]); }

    // Grabando ya: el mismo atajo la detiene
    Process {
        id: recordingCheck
        command: ["pidof", "wf-recorder"]
        onExited: code => {
            if (code === 0) Quickshell.execDetached([Paths.scripts + "/videos/record.sh"]);
            else root.capture();
        }
    }
    Process {
        id: grab
        onExited: code => {
            Hyprland.refreshToplevels();
            Hyprland.refreshMonitors();
            if (code === 0) root.active = true;
            else Quickshell.execDetached(["notify-send", "-a", "Screenshot", "Could not capture the screen", "grim failed"]);
        }
    }

    // Región elegida, en coordenadas lógicas del monitor `screen` (x, y relativas a él)
    function finish(screen, x, y, w, h) {
        active = false;
        const mon = Hyprland.monitorFor(screen)?.lastIpcObject ?? {};
        const k = mon.scale || 1;
        const px = `${Math.round(w * k)}x${Math.round(h * k)}+${Math.round(x * k)}+${Math.round(y * k)}`;
        const src = frozen(screen.name);
        const out = dir + "/snip-" + Date.now() + ".png";
        if (w < 2 || h < 2) { cleanup(); return; }
        switch (action) {
        case "share":
            cleanup();
            sharePicked(screen.name, Math.round(x), Math.round(y), Math.round(w), Math.round(h));
            break;
        case "copy":
            // Con carpeta en Settings → Interface → Save paths también queda guardada ahí ($5)
            Quickshell.execDetached(["bash", "-c",
                "magick \"$1\" -crop \"$2\" +repage \"$3\" && wl-copy -t image/png < \"$3\" "
                + "&& { [ -z \"$5\" ] || { mkdir -p \"$5\" && cp \"$3\" \"$5/Screenshot_$(date +%Y-%m-%d_%H.%M.%S).png\"; }; } "
                + "&& notify-send -a Screenshot -i \"$3\" \"$([ -n \"$5\" ] && echo 'Screenshot copied and saved' || echo 'Screenshot copied')\" \"$4\"; shift 5; rm -f \"$@\"",
                "_", src, px, out, `${Math.round(w)} × ${Math.round(h)}`, IiConfig.data?.screenSnip?.savePath ?? "", ...frozenFiles]);
            break;
        case "ocr":
            // ocr-region.sh recorta, copia el texto, avisa y borra la imagen
            Quickshell.execDetached(["bash", "-c", "cp \"$1\" \"$2\"; a=$2 b=$3 c=$4; shift 4; rm -f \"$@\"; \"$b\" \"$a\" \"$c\"",
                "_", src, out, Paths.scripts + "/images/ocr-region.sh", px, ...frozenFiles]);
            break;
        case "search":
            Quickshell.execDetached(["bash", "-c",
                "magick \"$1\" -crop \"$2\" +repage \"$3\" && bash \"$4\" \"$3\" "
                + "|| notify-send -a 'Google Lens' 'Image search failed'; rm -f \"$3\"; shift 4; rm -f \"$@\"",
                "_", src, px, out, Paths.scripts + "/images/lens-search.sh", ...frozenFiles]);
            break;
        case "record":
            cleanup();
            // wf-recorder quiere coordenadas lógicas del escritorio entero
            Quickshell.execDetached([Paths.scripts + "/videos/record.sh", "--region",
                `${Math.round(x + (mon.x ?? 0))},${Math.round(y + (mon.y ?? 0))} ${Math.round(w)}x${Math.round(h)}`]);
            break;
        }
    }

    // Lens desde la búsqueda: espera a que se cierre para no capturarla
    function search() { lensDelay.restart(); }
    Timer { id: lensDelay; interval: 300; onTriggered: root.start("search") }

    GlobalShortcut { name: "regionScreenshot"; description: "Screen snip"; onPressed: root.start("copy") }
    GlobalShortcut { name: "regionOcr"; description: "Text recognition"; onPressed: root.start("ocr") }
    GlobalShortcut { name: "regionSearch"; description: "Google Lens"; onPressed: root.start("search") }
    GlobalShortcut { name: "regionRecord"; description: "Record region"; onPressed: root.start("record") }

    IpcHandler {
        target: "region"
        function screenshot(): void { root.start("copy"); }
        function ocr(): void { root.start("ocr"); }
        function search(): void { root.start("search"); }
        function record(): void { root.start("record"); }
        function cancel(): void { root.cancel(); }
    }
}
