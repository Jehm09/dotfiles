pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// The config.json shared with the older scripts: wallpaper (written by switchwall.sh),
// monitor order (display scripts) and theme.
Singleton {
    id: root
    property var data: ({})
    // config.json was read fine, or doesn't exist (fresh install). A half-written JSON doesn't count
    property bool ready: false
    readonly property string wallpaperPath: data?.background?.wallpaperPath ?? ""
    readonly property var monitorWallpapers: data?.background?.monitorWallpapers ?? []
    readonly property var displayOrder: data?.display?.order ?? []
    readonly property var palette: data?.appearance?.palette ?? ({})
    // Transition when colors or wallpaper change (shared by switchwall.sh and end-4's shell)
    readonly property string transition: data?.appearance?.themeTransition ?? "circle"
    readonly property int transitionMs: data?.appearance?.themeTransitionDuration ?? 650
    readonly property var transitionStyles: [
        { value: "circle", label: "Circle", icon: "radio_button_unchecked" },
        { value: "center", label: "Center", icon: "filter_tilt_shift" },
        { value: "fade", label: "Fade", icon: "gradient" },
        { value: "dissolve", label: "Dissolve", icon: "grain" },
        { value: "wipe", label: "Wipe", icon: "swipe_right" },
        { value: "wave", label: "Wave", icon: "waves" },
        { value: "blur", label: "Blur", icon: "blur_on" },
        { value: "glitch", label: "Glitch", icon: "broken_image" },
        { value: "none", label: "None", icon: "block" }
    ]

    function wallpaperFor(screenName) {
        const own = monitorWallpapers.find(m => m.output === screenName);
        return own?.path || wallpaperPath;
    }

    // What gets drawn: if the wallpaper is huge (e.g. upscaled 4×), a resized copy. Qt doesn't decode images over
    // 256 MB and the wallpaper stayed unchanged. wallpaperFor still gives the original (the picker marks it).
    // ~/.cache/shell/wallpapers only keeps copies of the wallpapers in use
    property var fitted: ({})
    // While the script answers (a few ms; ~1 s if a copy must be made) nothing new is drawn: otherwise the huge
    // original would be tried and there'd be an extra transition when the copy arrives
    // true from startup: until the first answer it's unknown which wallpapers are huge
    property bool fitting: true
    function display(path) { return path in fitted ? fitted[path] : fitting ? "" : path; }
    function displayFor(screenName) { return display(wallpaperFor(screenName)); }
    readonly property var allWallpapers: [...new Set([wallpaperPath, ...monitorWallpapers.map(m => m.path)].filter(p => p))]
    // Copy at twice the largest monitor: sharp even if the wallpaper moves or zooms
    readonly property size fitSize: {
        const s = [...Quickshell.screens];
        return Qt.size(2 * Math.max(1920, ...s.map(x => x.width)), 2 * Math.max(1080, ...s.map(x => x.height)));
    }
    onAllWallpapersChanged: fitWallpapers()
    Component.onCompleted: fitWallpapers()
    onFitSizeChanged: fitWallpapers()
    // At startup wallpapers and monitors change together: wait a moment and, if it's already running, repeat when done
    function fitWallpapers() { fitting = true; fitDelay.restart(); }
    property bool fitAgain: false
    Timer {
        id: fitDelay
        interval: 50
        onTriggered: {
            if (root.allWallpapers.length === 0) { root.fitting = false; return; }
            if (fitProc.running) { root.fitAgain = true; return; }
            fitProc.command = [Paths.scripts + "/images/wallpaper-fit.sh", "--prune", String(root.fitSize.width), String(root.fitSize.height), ...root.allWallpapers];
            fitProc.running = true;
        }
    }
    Process {
        id: fitProc
        stdout: StdioCollector { onStreamFinished: {
            // Only the wallpapers in use: the same script deletes copies of the old ones (--prune)
            const map = {};
            for (const l of text.split("\n")) { const i = l.indexOf("|"); if (i > 0) map[l.slice(0, i)] = l.slice(i + 1); }
            root.fitted = map;
            if (root.fitAgain) { root.fitAgain = false; fitDelay.restart(); }
            else root.fitting = false;
        } }
    }
    // Distinct wallpapers on screen, left to right (the same order as the image matugen takes colors
    // from when each monitor has its own)
    readonly property var wallpapers: {
        const shown = [...Quickshell.screens].sort((a, b) => a.x - b.x).map(s => wallpaperFor(s.name)).filter(p => p);
        const unique = shown.filter((p, i) => shown.indexOf(p) === i);
        return unique.length ? unique : (wallpaperPath ? [wallpaperPath] : []);
    }

    // Writes to the shared config.json. jq-style path: ".appearance.palette.type". The change shows instantly
    // (data) and is saved through a queue: one jq at a time. Several loose jq runs (a slider being dragged) clobbered
    // each other's .tmp and the file ended up empty
    function write(path, value, then) { writeMany({ [path]: value }, then); }
    function writeMany(values, then) {
        const d = JSON.parse(JSON.stringify(data));
        for (const p in values) { setPath(d, p, values[p]); queued[p] = values[p]; }
        data = d;
        if (then && !queuedThen.includes(then)) queuedThen.push(then);
        flushDelay.restart();
    }
    function setPath(obj, path, value) {
        const keys = path.split(".").filter(k => k);
        let o = obj;
        for (const k of keys.slice(0, -1)) { if (typeof o[k] !== "object" || o[k] === null) o[k] = {}; o = o[k]; }
        o[keys[keys.length - 1]] = value;
    }
    // Plain JS objects: not used in bindings
    property var queued: ({})
    property var queuedThen: []
    Timer { id: flushDelay; interval: 150; onTriggered: root.flush() }
    function flush() {
        const paths = Object.keys(queued);
        if (writer.running || !paths.length) return;
        const expr = paths.map((p, i) => `${p} = $v${i}`).join(" | ");
        const args = paths.reduce((acc, p, i) => acc.concat(["--argjson", `v${i}`, JSON.stringify(queued[p])]), []);
        // Only replace the file if jq produced something (empty input gives empty output with exit code 0)
        const cmd = 'f="$1"; e="$2"; shift 2; t=$(mktemp "$f.XXXXXX") || exit 1; '
            + 'if jq "$@" "$e" "$f" > "$t" && [ -s "$t" ]; then chmod 644 "$t"; mv "$t" "$f"; else rm -f "$t"; exit 1; fi'
            + queuedThen.map(t => " && " + t).join("");
        queued = {};
        queuedThen = [];
        writer.command = ["bash", "-c", cmd, "_", Paths.iiConfigJson, expr, ...args];
        writer.running = true;
    }
    Process { id: writer; onExited: root.flush() }

    // Fixed themes (scripts/colors/themes/themes.json) and how to apply them: the theme becomes the one for its
    // mode and switches to that mode; "wallpaper" goes back to the wallpaper colors (matugen)
    property var themes: []
    readonly property string switchwall: `"${Paths.scripts}/colors/switchwall.sh" --noswitch`
    function useTheme(t) {
        rememberTheme(t.id);
        writeMany({ [`.appearance.palette.theme.${t.mode}`]: t.id, ".appearance.palette.source": "theme" }, `${switchwall} --mode ${t.mode}`);
    }
    // Recently used themes (including ones picked from end-4's shell: the change shows in the palette)
    function rememberTheme(id) {
        if (!id) return;
        const ap = Config.options.appearance;
        if (ap.recentThemes[0] === id) return;
        ap.recentThemes = [id, ...ap.recentThemes.filter(x => x !== id)].slice(0, 8);
    }
    property var seenThemes: null
    onPaletteChanged: {
        const t = palette?.theme ?? {};
        if (seenThemes && palette?.source === "theme")
            for (const mode of ["light", "dark"]) if (t[mode] && t[mode] !== seenThemes[mode]) rememberTheme(t[mode]);
        if (data?.appearance) seenThemes = { dark: t.dark, light: t.light };
    }
    function useWallpaperColors() { writeMany({ ".appearance.palette.source": "wallpaper" }, switchwall); }
    FileView {
        path: Paths.scripts + "/colors/themes/themes.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.themes = JSON.parse(text()).themes; } catch (e) { console.warn("IiConfig: themes.json:", e); } }
    }

    // Thumbnail of the current wallpaper (the original can be 10+ MB)
    FileView { id: previewInfo; path: Paths.state + "/quickshell/user/generated/wallpaper/preview.txt"; watchChanges: true; onFileChanged: reload() }
    readonly property string wallpaperThumb: {
        const [image, thumb] = (previewInfo.loaded ? previewInfo.text().trim() : "").split("\n");
        const src = image === wallpaperPath && thumb ? thumb : display(wallpaperPath);
        return src ? "file://" + src : "";
    }

    // Backup (scripts/system/config-backup.sh): saved a while after a good read and, if it shows up
    // empty or broken (and stays that way a few seconds: not a half write), the last good copy is restored
    readonly property string backupScript: Paths.scripts + "/system/config-backup.sh"
    Timer { id: backupDelay; interval: 10000; onTriggered: Quickshell.execDetached([root.backupScript, "save"]) }
    Timer { id: restoreDelay; interval: 3000; onTriggered: Quickshell.execDetached([root.backupScript, "restore"]) }

    FileView {
        path: Paths.iiConfigJson
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                // What's still queued isn't lost if an old version of the file arrives first
                const d = JSON.parse(text());
                for (const p in root.queued) root.setPath(d, p, root.queued[p]);
                root.data = d;
                root.ready = true;
                restoreDelay.stop();
                backupDelay.restart();
            } catch (e) { console.warn("IiConfig:", e); restoreDelay.restart(); }
        }
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) root.ready = true;
            restoreDelay.restart();
        }
    }
}
