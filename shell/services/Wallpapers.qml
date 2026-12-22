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
    // Equipo recién configurado, sin fondo: el del mockup (assets/wallpapers/midnight-hills.svg), pasado a PNG
    // en la carpeta de fondos para que switchwall saque los colores y aparezca en Settings → Background
    // En modo oscuro: el tema por defecto es Tokyo Night dark (gsettings de un equipo nuevo diría claro)
    readonly property string defaultSvg: Quickshell.shellPath("assets/wallpapers/midnight-hills.svg")
    readonly property string defaultPng: Paths.home + "/Pictures/Wallpapers/midnight-hills.png"
    function useDefault() {
        Quickshell.execDetached(["bash", "-c", 'mkdir -p "$(dirname "$2")" && { [ -f "$2" ] || rsvg-convert "$1" -o "$2"; } && exec "$3" --image "$2" --mode dark',
            "_", defaultSvg, defaultPng, Paths.scripts + "/colors/switchwall.sh"]);
    }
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
