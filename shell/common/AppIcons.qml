pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Resolves the icon of an app or notification. Never returns a broken path: without a real icon it
// returns "" and whoever shows it uses symbolFor() (a Material Symbol matching the type).
Singleton {
    id: root
    // .desktop entries load a moment after startup. Reading this inside the functions makes
    // the bindings that use them recompute once they're there.
    readonly property int entryCount: DesktopEntries.applications.values.length

    // Window classes that don't match their icon name
    readonly property var substitutions: ({
        "code-url-handler": "visual-studio-code", "Code": "visual-studio-code",
        "shell-settings": "preferences-system",
        "shell-calendar": "office-calendar",
        "shell-image": "image-viewer",
        "footclient": "foot", "pavucontrol-qt": "pavucontrol", "gnome-tweaks": "org.gnome.tweaks"
    })
    readonly property var regexSubstitutions: [
        [/^steam_app_(\d+)$/, "steam_icon_$1"],      // Steam games (Proton)
        [/^Minecraft.*/, "minecraft"],
        [/.*polkit.*/, "system-lock-screen"],
    ]

    // File of each installed app's icon with the theme from Settings → Appearance → Icons (or the app's own). Written by
    // icon_themes.py, which runs again when apps change; names that aren't there are looked up in the theme
    property var files: ({})
    function path(name) {
        const file = files[name];
        return file ? "file://" + file : name ? Quickshell.iconPath(name, true) : "";
    }
    function exists(name) { return path(name) !== ""; }
    FileView {
        path: Paths.cache + "/shell/app-icons.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.files = JSON.parse(text()); } catch (e) { console.warn("app-icons.json:", e); } }
    }
    onEntryCountChanged: mapDelay.restart()
    Timer { id: mapDelay; interval: 1000; running: true; onTriggered: Quickshell.execDetached([Paths.scripts + "/apps/icon_themes.py", "map"]) }

    // Icon name (not the path) for a window class or app id; "" if there's no real one.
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

    // App id of a window; XWayland ones (Proton games) sometimes only carry the class
    // Shell windows share the org.quickshell class: told apart by title
    readonly property var shellWindows: ({ "Shell Settings": "shell-settings", "Shell Calendar": "shell-calendar", "Shell Image": "shell-image" })
    function appIdOf(toplevel) {
        const id = toplevel?.wayland?.appId || toplevel?.lastIpcObject?.class || "";
        if (id === "org.quickshell") return shellWindows[toplevel?.title] ?? id;
        const pid = id && !(id in origins) && !iconName(id) ? toplevel?.lastIpcObject?.pid : 0;
        if (pid > 0) Qt.callLater(root.findOrigin, id, pid, toplevel.lastIpcObject.initialTitle ?? "");
        return id;
    }

    // Windows whose class says nothing (a game opened by a launcher is just "game.exe"): their process and the window itself
    // tell where they come from. Looked up once per class: { class: { steam, flatpak, icon, title } }
    property var origins: ({})
    property var originQueue: []
    function findOrigin(appId, pid, title) {
        if (appId in origins || originQueue.some(o => o.appId === appId)) return;
        originQueue = [...originQueue, { appId, pid, title }];
        if (!originScan.running) nextOrigin();
    }
    function nextOrigin() {
        const next = originQueue[0];
        if (!next) return;
        originScan.command = ["python3", Paths.scripts + "/apps/window_origin.py", next.appId, String(next.pid)];
        originScan.running = true;
    }
    Process {
        id: originScan
        stdout: StdioCollector { id: originOut }
        onExited: {
            const [done, ...rest] = root.originQueue;
            let found = {};
            try { found = JSON.parse(originOut.text); } catch (e) { console.warn("window_origin.py:", done.appId, e); }
            root.originQueue = rest;
            root.origins = Object.assign({}, root.origins, { [done.appId]: Object.assign({ title: done.title }, found) });
            Qt.callLater(root.nextOrigin);
        }
    }

    function forApp(appId) {
        const name = iconName(appId);
        if (name) return path(name);
        // The Steam game's icon, the one the window carries or, at worst, the launcher's
        const from = origins[appId];
        if (!from) return "";
        if (from.steam && exists("steam_icon_" + from.steam)) return path("steam_icon_" + from.steam);
        if (from.icon) return "file://" + from.icon;
        const launcher = from.flatpak ? iconName(from.flatpak) : "";
        return path(launcher);
    }

    // Installed Steam games: { appid: name }, from each library's appmanifest_*.acf. If a game shows up
    // that isn't there (installed after the shell started) it's read again, at most once a minute
    property var steamGames: ({})
    property real steamScannedAt: 0
    // Called from nameFor (inside bindings): the check is deferred so no state is read or written there
    function rescanSteam() { Qt.callLater(root.startSteamScan); }
    function startSteamScan() {
        if (steamScan.running || Date.now() - steamScannedAt < 60000) return;
        steamScannedAt = Date.now();
        steamScan.running = true;
    }
    Process {
        id: steamScan
        running: true
        command: ["sh", "-c", 'for s in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do '
            + 'sed -n "s/.*\\"path\\"[[:space:]]*\\"\\(.*\\)\\"/\\1/p" "$s/steamapps/libraryfolders.vdf" 2>/dev/null; done | sort -u | while read -r lib; do '
            + 'for f in "$lib"/steamapps/appmanifest_*.acf; do [ -f "$f" ] && a=$(sed -n "s/^[[:space:]]*\\"appid\\"[[:space:]]*\\"\\(.*\\)\\"/\\1/p" "$f" | head -1); n=$(sed -n "s/^[[:space:]]*\\"name\\"[[:space:]]*\\"\\(.*\\)\\"/\\1/p" "$f" | head -1); echo "$a|$n"; done; done']
        stdout: StdioCollector { onStreamFinished: {
            const games = {};
            for (const l of text.split("\n")) { const i = l.indexOf("|"); if (i > 0) games[l.slice(0, i)] = l.slice(i + 1); }
            root.steamGames = games;
        } }
    }

    // Readable app name (its .desktop one if it has it)
    function nameFor(appId) {
        if (!appId || entryCount < 0) return "";
        // Steam games (Proton): the name from their manifest; many don't title their window
        const steamId = appId.match(/^steam_app_(\d+)$/)?.[1];
        if (steamId) { if (!(steamId in steamGames)) rescanSteam(); return steamGames[steamId] ?? ""; }
        if (appId === "shell-settings") return "Settings";
        if (appId === "shell-calendar") return "Calendar";
        if (appId === "shell-image") return "Image";
        const entry = DesktopEntries.byId(appId) ?? DesktopEntries.heuristicLookup(appId);
        if (entry) return entry.name || appId;
        const from = origins[appId];
        return (from && (steamGames[from.steam] || from.title)) || appId;
    }

    // App icon from some .desktop entry (the colored ones). The theme's generic ones (camera-video, dialog-*,
    // *-symbolic) are monochrome and the KDE theme paints them in whatever text color applies: sometimes they end up
    // invisible on the dark background, so those become a Material symbol (symbolFor).
    readonly property var genericIcon: /-symbolic$|^(dialog|camera|audio|video|media|multimedia|network|battery|input|drive|computer|printer|phone|weather|folder|user|system|document|edit|go|list|mail|view|window|zoom|appointment|call|process|security|software|emblem|face|image|preferences|help|object|format|insert|bookmark|contact|alarm|notification|appointment|changes|task|player|microphone|display|preferences)[-_]/
    function isAppIcon(name) {
        if (!name || entryCount < 0) return false;
        if (DesktopEntries.applications.values.some(e => e.icon === name)) return true;
        return !genericIcon.test(name);
    }

    // Icon name of a notification: the app_icon or, if it sent the image as a theme name
    // (notify-send -i does that), the one Quickshell turns into image://icon/<name>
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
        if (isAppIcon(icon) && exists(icon)) return path(icon);
        return forApp(n.desktopEntry) || (icon ? "" : forApp(n.appName));
    }

    // Fallback by type: words from the app name and the title.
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

    // Kind of notification → its icon and tone (a Theme color). The app decides first (this list, then its .desktop); if it says nothing, the title.
    // null = unknown: whoever shows it uses the app's own icon.
    readonly property var appKinds: [
        [/discord|vesktop|webcord|telegram|whatsapp|zapzap|\bsignal\b|slack|\bteams\b|\belement\b|messages/i, "message"],
        [/thunderbird|geary|evolution|gmail|mail/i, "mail"],
        [/calendar/i, "calendar"], [/pomodoro|timer|\bclocks?\b|alarm/i, "alarm"],
        [/steam|lutris|heroic|gamemode|mangohud|minecraft/i, "game"],
        [/screenshot|text recognition|color ?picker|grim|satty|flameshot/i, "capture"], [/record|\bobs\b/i, "record"],
        [/tidal|glassy|spotify|music|mpv|vlc|player/i, "music"],
        [/\bzed\b|\bcode\b|vscod|jetbrains|\bidea\b|terminal|kitty|ghostty|\bfoot\b|claude|\bgit/i, "code"],
        [/dotfiles|pacman|yay|paru|packagekit|update/i, "update"],
        [/^usb$|udisk/i, "usb"], [/camera/i, "camera"], [/bluetooth|blueman/i, "bluetooth"],
        [/network ?manager|nm-applet|vpn/i, "network"], [/kde ?connect/i, "phone"]
    ]
    // Apps that aren't in the list above: what their .desktop says they are, so new ones work by themselves
    readonly property var categoryKinds: [
        [["InstantMessaging", "Chat", "IRCClient", "Telephony", "VideoConference"], "message"], [["Email"], "mail"], [["Calendar"], "calendar"],
        [["Clock"], "alarm"], [["Game"], "game"], [["Recorder"], "record"], [["Development", "IDE", "TextEditor", "TerminalEmulator"], "code"],
        [["FileTransfer", "P2P"], "download"], [["PackageManager"], "update"], [["Security"], "security"], [["Audio", "Music", "Player", "AudioVideo", "Video"], "music"]
    ]
    function kindByCategory(n) {
        if (entryCount < 0) return null;
        const find = id => id ? (DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id)) : null;
        const own = Array.from((find(n.desktopEntry) ?? find(n.appName))?.categories ?? []);
        for (const [names, kind] of categoryKinds) if (names.some(c => own.includes(c))) return kinds[kind];
        return null;
    }
    readonly property var textKinds: [
        [/battery|charg/i, "battery"], [/screenshot|copied|clipboard/i, "capture"], [/update|upgrade/i, "update"], [/download/i, "download"],
        [/usb|device (added|removed|connected|disconnected)/i, "usb"], [/bluetooth/i, "bluetooth"], [/wi-?fi|network|ethernet|vpn/i, "network"],
        [/password|authenticat|security|login/i, "security"], [/volume|audio|microphone/i, "sound"], [/error|fail|crash/i, "error"], [/warning/i, "warning"]
    ]
    readonly property var kinds: ({
        message: { icon: "forum", tone: "primary" }, mail: { icon: "mail", tone: "secondary" }, calendar: { icon: "event", tone: "tertiary" },
        alarm: { icon: "alarm", tone: "warn" }, game: { icon: "sports_esports", tone: "ok" }, capture: { icon: "screenshot_region", tone: "outline" },
        record: { icon: "screen_record", tone: "error" }, music: { icon: "music_note", tone: "secondary" }, code: { icon: "terminal", tone: "secondary" },
        update: { icon: "system_update_alt", tone: "tertiary" }, usb: { icon: "usb", tone: "outline" }, camera: { icon: "videocam", tone: "outline" },
        bluetooth: { icon: "bluetooth", tone: "primary" }, network: { icon: "lan", tone: "primary" }, phone: { icon: "smartphone", tone: "ok" },
        battery: { icon: "battery_alert", tone: "warn" }, download: { icon: "download", tone: "ok" }, security: { icon: "lock", tone: "warn" },
        sound: { icon: "volume_up", tone: "primary" }, error: { icon: "error", tone: "error" }, warning: { icon: "warning", tone: "warn" }
    })
    function kindOf(n) {
        if (!n) return null;
        const app = `${n.appName ?? ""} ${n.desktopEntry ?? ""}`.trim(), text = n.summary ?? "", hint = String(n.hints?.category ?? "");
        for (const [re, kind] of appKinds) if (re.test(app)) return kinds[kind];
        // Standard categories of the notification spec
        const byHint = { im: "message", email: "mail", device: "usb", network: "network", transfer: "download" }[hint.split(".")[0]];
        if (byHint) return kinds[byHint];
        const byCategory = kindByCategory(n);
        if (byCategory) return byCategory;
        for (const [re, kind] of textKinds) if (re.test(text)) return kinds[kind];
        return null;
    }

    function symbolFor(appName, summary, iconName) {
        const text = `${iconName || ""} ${appName || ""} ${summary || ""}`;
        for (const [re, sym] of symbolRules) if (re.test(text)) return sym;
        return "notifications";
    }
}
