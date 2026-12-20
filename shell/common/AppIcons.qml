pragma Singleton
import QtQuick
import Quickshell

// Resuelve el ícono de una app o notificación. Nunca devuelve una ruta rota: si no hay ícono real,
// devuelve "" y quien lo muestre usa symbolFor() (un Material Symbol acorde al tipo).
Singleton {
    id: root
    // Las entradas .desktop cargan un momento después de arrancar. Leer esto dentro de las funciones
    // hace que los bindings que las usan se recalculen cuando ya están.
    readonly property int entryCount: DesktopEntries.applications.values.length

    // Clases de ventana que no coinciden con el nombre de su ícono
    readonly property var substitutions: ({
        "code-url-handler": "visual-studio-code", "Code": "visual-studio-code",
        "shell-settings": "preferences-system",
        "shell-calendar": "office-calendar",
        "shell-image": "image-viewer",
        "footclient": "foot", "pavucontrol-qt": "pavucontrol", "gnome-tweaks": "org.gnome.tweaks"
    })
    readonly property var regexSubstitutions: [
        [/^steam_app_(\d+)$/, "steam_icon_$1"],      // juegos de Steam (Proton)
        [/^Minecraft.*/, "minecraft"],
        [/.*polkit.*/, "system-lock-screen"],
    ]

    function exists(name) { return !!name && Quickshell.iconPath(name, true) !== ""; }

    // Nombre del ícono (no la ruta) para una clase de ventana o id de app; "" si no hay ninguno real.
    function iconName(appId) {
        if (!appId || entryCount < 0) return "";
        const sub = substitutions[appId] ?? substitutions[appId.toLowerCase()];
        if (appId.startsWith("shell-") && exists(sub)) return sub;
        const entry = DesktopEntries.byId(appId) ?? DesktopEntries.heuristicLookup(appId);
        if (entry && exists(entry.icon)) return entry.icon;
        if (exists(sub)) return sub;
        for (const [re, rep] of regexSubstitutions) {
            const guess = appId.replace(re, rep);
            if (guess !== appId && exists(guess)) return guess;
        }
        const last = appId.split(".").pop();
        for (const guess of [appId, appId.toLowerCase(), last, last.toLowerCase(), appId.toLowerCase().replace(/[ _]/g, "-")])
            if (exists(guess)) return guess;
        return "";
    }

    // Id de app de una ventana; las de XWayland (juegos con Proton) a veces solo traen la clase
    // Las ventanas del shell comparten la clase org.quickshell: se distinguen por título
    readonly property var shellWindows: ({ "Shell Settings": "shell-settings", "Shell Calendar": "shell-calendar", "Shell Image": "shell-image" })
    function appIdOf(toplevel) {
        const id = toplevel?.wayland?.appId || toplevel?.lastIpcObject?.class || "";
        return id === "org.quickshell" ? (shellWindows[toplevel?.title] ?? id) : id;
    }

    function forApp(appId) {
        const name = iconName(appId);
        return name ? Quickshell.iconPath(name, true) : "";
    }

    // Nombre legible de la app (el de su .desktop si lo tiene)
    function nameFor(appId) {
        if (!appId || entryCount < 0) return "";
        if (/^steam_app_\d+$/.test(appId)) return "";   // juegos de Steam: el nombre útil es el título
        if (appId === "shell-settings") return "Settings";
        if (appId === "shell-calendar") return "Calendar";
        if (appId === "shell-image") return "Image";
        const entry = DesktopEntries.byId(appId) ?? DesktopEntries.heuristicLookup(appId);
        return entry?.name || appId;
    }

    // Ícono de app de alguna entrada .desktop (los de color). Los genéricos del tema (camera-video, dialog-*,
    // *-symbolic) son monocromos y el tema de KDE los pinta del color de texto que le toque: a veces quedan
    // invisibles sobre el fondo oscuro, así que esos van como símbolo Material (symbolFor).
    readonly property var genericIcon: /-symbolic$|^(dialog|camera|audio|video|media|multimedia|network|battery|input|drive|computer|printer|phone|weather|folder|user|system|document|edit|go|list|mail|view|window|zoom|appointment|call|process|security|software|emblem|face|image|preferences|help|object|format|insert|bookmark|contact|alarm|notification|appointment|changes|task|player|microphone|display|preferences)[-_]/
    function isAppIcon(name) {
        if (!name || entryCount < 0) return false;
        if (DesktopEntries.applications.values.some(e => e.icon === name)) return true;
        return !genericIcon.test(name);
    }

    // Nombre de ícono de una notificación: el app_icon o, si mandó la imagen como nombre del tema
    // (notify-send -i lo hace), el que Quickshell convierte en image://icon/<nombre>
    function notificationIconName(n) {
        const img = n?.image ?? "";
        return img.startsWith("image://icon/") ? decodeURIComponent(img.slice(13)) : (n?.appIcon ?? "");
    }

    function forNotification(n) {
        if (!n) return "";
        if (n.image && !n.image.startsWith("image://icon/")) return n.image;
        const icon = notificationIconName(n);
        if (icon.startsWith("/")) return "file://" + icon;
        if (icon.startsWith("file://") || icon.startsWith("image://")) return icon;
        if (isAppIcon(icon) && exists(icon)) return Quickshell.iconPath(icon, true);
        return forApp(n.desktopEntry) || (icon ? "" : forApp(n.appName));
    }

    // Respaldo por tipo: palabras del nombre de la app y del título.
    readonly property var symbolRules: [
        [/camera|webcam|videocam/i, "videocam"],
        [/alarm|timer|pomodoro/i, "alarm"],
        [/usb|device (added|removed|connected|disconnected)|udisk|mount/i, "usb"],
        [/copied|clipboard|cliphist/i, "content_paste"],
        [/screenshot|screen ?shot|snip|captura/i, "screenshot_region"],
        [/record/i, "screen_record"],
        [/update|upgrade|pacman|yay|paru/i, "system_update_alt"],
        [/battery|power|charg/i, "battery_alert"],
        [/wi-?fi|network|ethernet|vpn|connect/i, "wifi"],
        [/bluetooth/i, "bluetooth"],
        [/volume|audio|sound|mic/i, "volume_up"],
        [/mail|gmail|thunderbird/i, "mail"],
        [/download|transfer/i, "download"],
        [/calendar|event|remind/i, "event"],
        [/music|spotify|song/i, "music_note"],
        [/discord|telegram|whatsapp|message|chat|signal|slack/i, "chat"],
        [/steam|game/i, "sports_esports"],
        [/error|fail|crash/i, "error"],
        [/warn/i, "warning"],
        [/dialog-information|info/i, "info"],
    ]

    function symbolFor(appName, summary, iconName) {
        const text = `${iconName || ""} ${appName || ""} ${summary || ""}`;
        for (const [re, sym] of symbolRules) if (re.test(text)) return sym;
        return "notifications";
    }
}
