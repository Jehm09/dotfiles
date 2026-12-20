pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Blur detrás de la barra y los paneles (Settings → Appearance). Es una regla de capa de Hyprland con
// nombre que se rehace al cambiar, sin recargar Hyprland. Se guarda en hypr-blur.lua,
// que hyprland.lua carga al arrancar, y se aplica también al iniciar el shell (sirve en ./dev).
Singleton {
    id: root
    readonly property string file: Paths.shellState + "/hypr-blur.lua"
    readonly property bool enabled: Config.options.appearance.blur
    // Paneles con fondo semitransparente; los popovers de la barra se difuminan con blur_popups. El launcher no:
    // es opaco y el blur solo se notaba cortándose de golpe al desvanecerse (cierre a tirones)
    readonly property string namespaces: "^shell:(bar|sidebar|notifications|media|osd|session)$"

    function lua() {
        return [
            "-- Generado por Settings → Appearance del shell. No editar a mano.",
            // La regla nueva (la última) manda; la anterior se apaga si el estado de Lua la conservó
            "if SHELL_BLUR_RULE ~= nil then SHELL_BLUR_RULE:set_enabled(false) end",
            `SHELL_BLUR_RULE = hl.layer_rule({ name = "shell-blur", match = { namespace = "${namespaces}" }, blur = ${enabled}, blur_popups = ${enabled}, ignore_alpha = 0.3 })`,
            ""
        ].join("\n");
    }

    function apply() {
        const code = lua();
        file_.setText(code);
        // Sin los comentarios: si el código empieza con "--", hyprctl lo toma como una opción y no aplica nada
        Quickshell.execDetached(["hyprctl", "eval", code.replace(/^--.*\n/gm, "")]);
    }
    onEnabledChanged: apply()

    FileView { id: file_; path: root.file; preload: false }
}
