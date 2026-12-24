pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Lectura (solo lectura) del config.json que comparten los scripts heredados: fondo de pantalla
// (switchwall.sh lo escribe), orden de monitores (scripts de pantallas) y tema.
Singleton {
    id: root
    property var data: ({})
    // Se leyó bien el config.json, o no existe (equipo recién instalado). Un JSON a medio escribir no cuenta
    property bool ready: false
    readonly property string wallpaperPath: data?.background?.wallpaperPath ?? ""
    readonly property var monitorWallpapers: data?.background?.monitorWallpapers ?? []
    readonly property var displayOrder: data?.display?.order ?? []
    readonly property var palette: data?.appearance?.palette ?? ({})
    // Transición al cambiar colores o fondo (la comparten switchwall.sh y el shell de end-4)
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

    // Lo que se dibuja: si el fondo es enorme (p. ej. reescalado 4×), una copia ajustada. Qt no decodifica imágenes de
    // más de 256 MB y el fondo quedaba sin cambiar. wallpaperFor sigue dando el original (el selector lo marca).
    // En ~/.cache/shell/wallpapers quedan solo las copias de los fondos puestos
    property var fitted: ({})
    // Mientras el script responde (unos ms; ~1 s si hay que crear la copia) no se dibuja nada nuevo: si no, se
    // intentaría el original enorme y habría una transición de más al llegar la copia
    // true desde el arranque: hasta la primera respuesta no se sabe qué fondos son enormes
    property bool fitting: true
    function display(path) { return path in fitted ? fitted[path] : fitting ? "" : path; }
    function displayFor(screenName) { return display(wallpaperFor(screenName)); }
    readonly property var allWallpapers: [...new Set([wallpaperPath, ...monitorWallpapers.map(m => m.path)].filter(p => p))]
    // Copia del doble del monitor más grande: nítida aunque el fondo se mueva o se acerque
    readonly property size fitSize: {
        const s = [...Quickshell.screens];
        return Qt.size(2 * Math.max(1920, ...s.map(x => x.width)), 2 * Math.max(1080, ...s.map(x => x.height)));
    }
    onAllWallpapersChanged: fitWallpapers()
    Component.onCompleted: fitWallpapers()
    onFitSizeChanged: fitWallpapers()
    // Al arrancar cambian juntos los fondos y los monitores: se espera un momento y, si ya corre, se repite al terminar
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
            // Solo los fondos puestos: las copias de los anteriores las borra el mismo script (--prune)
            const map = {};
            for (const l of text.split("\n")) { const i = l.indexOf("|"); if (i > 0) map[l.slice(0, i)] = l.slice(i + 1); }
            root.fitted = map;
            if (root.fitAgain) { root.fitAgain = false; fitDelay.restart(); }
            else root.fitting = false;
        } }
    }
    // Fondos distintos en pantalla, de izquierda a derecha (el mismo orden de la imagen de la que matugen saca los
    // colores cuando cada monitor tiene el suyo)
    readonly property var wallpapers: {
        const shown = [...Quickshell.screens].sort((a, b) => a.x - b.x).map(s => wallpaperFor(s.name)).filter(p => p);
        const unique = shown.filter((p, i) => shown.indexOf(p) === i);
        return unique.length ? unique : (wallpaperPath ? [wallpaperPath] : []);
    }

    // Escribe en el config.json compartido. path estilo jq: ".appearance.palette.type". El cambio se ve al instante
    // (data) y se guarda en cola: un solo jq a la vez. Con varios jq sueltos (un slider arrastrándose) se pisaban el
    // .tmp y el archivo quedaba vacío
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
    // Objetos JS planos: no se usan en bindings
    property var queued: ({})
    property var queuedThen: []
    Timer { id: flushDelay; interval: 150; onTriggered: root.flush() }
    function flush() {
        const paths = Object.keys(queued);
        if (writer.running || !paths.length) return;
        const expr = paths.map((p, i) => `${p} = $v${i}`).join(" | ");
        const args = paths.reduce((acc, p, i) => acc.concat(["--argjson", `v${i}`, JSON.stringify(queued[p])]), []);
        // Solo se reemplaza el archivo si jq dejó algo (con la entrada vacía sale vacío y con código 0)
        const cmd = 'f="$1"; e="$2"; shift 2; t=$(mktemp "$f.XXXXXX") || exit 1; '
            + 'if jq "$@" "$e" "$f" > "$t" && [ -s "$t" ]; then chmod 644 "$t"; mv "$t" "$f"; else rm -f "$t"; exit 1; fi'
            + queuedThen.map(t => " && " + t).join("");
        queued = {};
        queuedThen = [];
        writer.command = ["bash", "-c", cmd, "_", Paths.iiConfigJson, expr, ...args];
        writer.running = true;
    }
    Process { id: writer; onExited: root.flush() }

    // Temas fijos (scripts/colors/themes/themes.json) y cómo aplicarlos: el tema queda como el de su
    // modo y se pasa a ese modo; "wallpaper" vuelve a los colores del fondo (matugen)
    property var themes: []
    readonly property string switchwall: `"${Paths.scripts}/colors/switchwall.sh" --noswitch`
    function useTheme(t) {
        rememberTheme(t.id);
        writeMany({ [`.appearance.palette.theme.${t.mode}`]: t.id, ".appearance.palette.source": "theme" }, `${switchwall} --mode ${t.mode}`);
    }
    // Últimos temas usados (también los que se eligen desde el shell de end-4: se ve el cambio en la paleta)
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

    // Miniatura del fondo actual (el original puede pesar 10+ MB)
    FileView { id: previewInfo; path: Paths.state + "/quickshell/user/generated/wallpaper/preview.txt"; watchChanges: true; onFileChanged: reload() }
    readonly property string wallpaperThumb: {
        const [image, thumb] = (previewInfo.loaded ? previewInfo.text().trim() : "").split("\n");
        const src = image === wallpaperPath && thumb ? thumb : display(wallpaperPath);
        return src ? "file://" + src : "";
    }

    // Copia de seguridad (scripts/system/config-backup.sh): se guarda un rato después de leerlo bien y, si aparece
    // vacío o roto (y sigue así unos segundos: no es una escritura a medias), se vuelve a la última copia buena
    readonly property string backupScript: Paths.scripts + "/system/config-backup.sh"
    Timer { id: backupDelay; interval: 10000; onTriggered: Quickshell.execDetached([root.backupScript, "save"]) }
    Timer { id: restoreDelay; interval: 3000; onTriggered: Quickshell.execDetached([root.backupScript, "restore"]) }

    FileView {
        path: Paths.iiConfigJson
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                // Lo que sigue en cola no se pierde si llega antes una versión vieja del archivo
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
