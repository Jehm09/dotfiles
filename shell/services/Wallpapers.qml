pragma Singleton
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import qs.common

// Carpeta de fondos (Settings → Background) y cambio de fondo con switchwall.sh, que además
// regenera los colores de todo (matugen).
Singleton {
    id: root
    readonly property string current: IiConfig.wallpaperPath
    readonly property string directory: Config.options.background.wallpaperDir
        || (current ? current.slice(0, current.lastIndexOf("/")) : Paths.home + "/Pictures/Wallpapers")
    readonly property alias model: folder

    FolderListModel {
        id: folder
        folder: "file://" + root.directory
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.gif", "*.avif", "*.jxl", "*.mp4", "*.webm", "*.mkv"]
        showDirs: false
        sortField: FolderListModel.Name
    }

    // mode: "dark"/"light" para cambiar de modo junto con el fondo; settle: segundos que switchwall espera
    // antes de congelar la pantalla (que el selector termine de cerrarse y no salga en la captura)
    function set(path, output, mode, settle) {
        const cmd = ["env", "SWITCHWALL_SETTLE=" + (settle || ""), Paths.scripts + "/colors/switchwall.sh", "--image", path];
        if (output) cmd.push("--output", output);
        if (mode) cmd.push("--mode", mode);
        Quickshell.execDetached(cmd);
    }
    // Fondos incluidos (assets/wallpapers/*.svg, estilo plano). Se pasan a PNG en ~/Pictures/Wallpapers la primera
    // vez que se eligen, para que switchwall saque los colores y aparezcan también en la carpeta
    readonly property var builtins: [
        { name: "midnight-hills", label: "Midnight hills" }, { name: "milky-way", label: "Milky way" },
        { name: "eclipse", label: "Eclipse" }, { name: "nebula-waves", label: "Nebula waves" }]
    // Miniatura ya renderizada: QtSvg no entiende los degradados en % ni los desenfoques de estos SVG
    function builtinThumb(name) { return Quickshell.shellPath(`assets/wallpapers/thumbs/${name}.png`); }
    function builtinPng(name) { return `${Paths.home}/Pictures/Wallpapers/${name}.png`; }
    // Pasa a PNG los que falten y aplica `name` (output: solo ese monitor; mode: dark/light)
    // Se convierte a un archivo oculto y después se mueve: la grilla veía el PNG a medio escribir
    function useBuiltin(name, output, mode) {
        const args = ["--image", builtinPng(name)];
        if (output) args.push("--output", output);
        if (mode) args.push("--mode", mode);
        Quickshell.execDetached(["bash", "-c", 'dir="$1"; src="$2"; shift 2; mkdir -p "$dir" || exit 1; for f in "$src"/*.svg; do '
            + 'out="$dir/$(basename "${f%.svg}").png"; [ -f "$out" ] || { rsvg-convert "$f" -o "$dir/.tmp.png" && mv "$dir/.tmp.png" "$out"; }; done; exec "$@"',
            "_", Paths.home + "/Pictures/Wallpapers", Quickshell.shellPath("assets/wallpapers"),
            Paths.scripts + "/colors/switchwall.sh", ...args]);
    }
    // Equipo recién configurado, sin fondo: midnight-hills (el del mockup), en modo oscuro: el tema por defecto
    // es Tokyo Night dark (gsettings de un equipo nuevo diría claro)
    function useDefault() { useBuiltin("midnight-hills", "", "dark"); }
    // Al arrancar (lo llama shell.qml: este singleton solo existe cuando alguien lo usa). Solo en un equipo recién
    // instalado, sin ningún fondo en la config compartida: nunca pisa uno elegido, aunque su archivo ya no exista
    function ensureDefault() { defaultCheck.tries = 0; defaultCheck.restart(); }
    Timer {
        id: defaultCheck
        property int tries: 0
        interval: 1000; repeat: true
        onTriggered: {
            // Espera a leer la config compartida (máx. ~30 s); si no se pudo leer, no toca nada
            if (!IiConfig.ready && ++tries < 30) return;
            stop();
            if (IiConfig.ready && root.current === "" && IiConfig.monitorWallpapers.length === 0) root.useDefault();
        }
    }

    // output: solo ese monitor ("" = todos)
    function random(output) {
        if (folder.count === 0) return;
        const now = output ? IiConfig.wallpaperFor(output) : current;
        let i = Math.floor(Math.random() * folder.count);
        if (folder.get(i, "filePath") === now && folder.count > 1) i = (i + 1) % folder.count;
        set(folder.get(i, "filePath"), output);
    }
}
