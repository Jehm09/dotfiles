pragma Singleton
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import qs.common

// Wallpaper folder (Settings → Background) and wallpaper change with switchwall.sh, which also
// regenerates everyone's colors (matugen).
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

    // mode: "dark"/"light" to switch mode along with the wallpaper; settle: seconds switchwall waits
    // before freezing the screen (so the picker finishes closing and isn't in the capture)
    function set(path, output, mode, settle) {
        const cmd = ["env", "SWITCHWALL_SETTLE=" + (settle || ""), Paths.scripts + "/colors/switchwall.sh", "--image", path];
        if (output) cmd.push("--output", output);
        if (mode) cmd.push("--mode", mode);
        Quickshell.execDetached(cmd);
    }
    // Bundled wallpapers (assets/wallpapers/*.svg, flat style). Converted to PNG in ~/Pictures/Wallpapers the first
    // time they're picked, so switchwall can take colors from them and they also show up in the folder
    readonly property var builtins: [
        { name: "midnight-hills", label: "Midnight hills" }, { name: "milky-way", label: "Milky way" },
        { name: "eclipse", label: "Eclipse" }, { name: "nebula-waves", label: "Nebula waves" }]
    // Pre-rendered thumbnail: QtSvg doesn't understand the % gradients or blurs in these SVGs
    function builtinThumb(name) { return Quickshell.shellPath(`assets/wallpapers/thumbs/${name}.png`); }
    function builtinPng(name) { return `${Paths.home}/Pictures/Wallpapers/${name}.png`; }
    // Converts the missing ones to PNG and applies `name` (output: that monitor only; mode: dark/light)
    // Converted to a hidden file, then moved: the grid saw the half-written PNG
    function useBuiltin(name, output, mode) {
        const args = ["--image", builtinPng(name)];
        if (output) args.push("--output", output);
        if (mode) args.push("--mode", mode);
        Quickshell.execDetached(["bash", "-c", 'dir="$1"; src="$2"; shift 2; mkdir -p "$dir" || exit 1; for f in "$src"/*.svg; do '
            + 'out="$dir/$(basename "${f%.svg}").png"; [ -f "$out" ] || { rsvg-convert "$f" -o "$dir/.tmp.png" && mv "$dir/.tmp.png" "$out"; }; done; exec "$@"',
            "_", Paths.home + "/Pictures/Wallpapers", Quickshell.shellPath("assets/wallpapers"),
            Paths.scripts + "/colors/switchwall.sh", ...args]);
    }
    // Freshly set up machine with no wallpaper: midnight-hills, in dark mode: the default theme
    // is Tokyo Night dark (gsettings on a new machine would say light)
    function useDefault() { useBuiltin("midnight-hills", "", "dark"); }
    // At startup (shell.qml calls it: this singleton only exists when something uses it). Only on a freshly
    // installed machine with no wallpaper in the shared config: never overrides a chosen one, even if its file is gone
    function ensureDefault() { defaultCheck.tries = 0; defaultCheck.restart(); }
    Timer {
        id: defaultCheck
        property int tries: 0
        interval: 1000; repeat: true
        onTriggered: {
            // Wait to read the shared config (max ~30 s); if it can't be read, touch nothing
            if (!IiConfig.ready && ++tries < 30) return;
            stop();
            if (IiConfig.ready && root.current === "" && IiConfig.monitorWallpapers.length === 0) root.useDefault();
        }
    }

    // output: that monitor only ("" = all)
    function random(output) {
        if (folder.count === 0) return;
        const now = output ? IiConfig.wallpaperFor(output) : current;
        let i = Math.floor(Math.random() * folder.count);
        if (folder.get(i, "filePath") === now && folder.count > 1) i = (i + 1) % folder.count;
        set(folder.get(i, "filePath"), output);
    }
}
