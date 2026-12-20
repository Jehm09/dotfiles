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
    // Ya se intentó leer el config.json (aunque no exista: equipo recién instalado)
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
    // Fondos distintos en pantalla, de izquierda a derecha (el mismo orden de la imagen de la que matugen saca los
    // colores cuando cada monitor tiene el suyo)
    readonly property var wallpapers: {
        const shown = [...Quickshell.screens].sort((a, b) => a.x - b.x).map(s => wallpaperFor(s.name)).filter(p => p);
        const unique = shown.filter((p, i) => shown.indexOf(p) === i);
        return unique.length ? unique : (wallpaperPath ? [wallpaperPath] : []);
    }

    // Escribe un valor en el config.json compartido (jq). path estilo jq: ".appearance.palette.type"
    function write(path, value, then) {
        const cmd = "f=\"$1\"; jq --argjson v \"$2\" \"" + path + " = \\$v\" \"$f\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\"" + (then ? " && " + then : "");
        Quickshell.execDetached(["bash", "-c", cmd, "_", Paths.iiConfigJson, JSON.stringify(value)]);
    }

    // Varios valores de una vez (un solo jq, sin carreras): { ".a.b": valor, ... }
    function writeMany(values, then) {
        const paths = Object.keys(values);
        const expr = paths.map((p, i) => `${p} = $v${i}`).join(" | ");
        const args = paths.reduce((acc, p, i) => acc.concat(["--argjson", `v${i}`, JSON.stringify(values[p])]), []);
        const cmd = 'f="$1"; e="$2"; shift 2; jq "$@" "$e" "$f" > "$f.tmp" && mv "$f.tmp" "$f"' + (then ? " && " + then : "");
        Quickshell.execDetached(["bash", "-c", cmd, "_", Paths.iiConfigJson, expr, ...args]);
    }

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
        const src = image === wallpaperPath && thumb ? thumb : wallpaperPath;
        return src ? "file://" + src : "";
    }

    FileView {
        path: Paths.iiConfigJson
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.data = JSON.parse(text()); } catch (e) { console.warn("IiConfig:", e); }
            root.ready = true;
        }
        onLoadFailed: root.ready = true
    }
}
