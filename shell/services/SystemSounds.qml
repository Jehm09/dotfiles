pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Networking
import qs.common

// Shell sounds (Settings → Sound → System sounds). Played with pw-play on their own "System sounds"
// stream (Notification role), with a volume separate from music. Theme: any installed in
// /usr/share/sounds or ~/.local/share/sounds; if the chosen one lacks a sound, another theme's is used.
Singleton {
    id: root
    readonly property var cfg: Config.options.sound.system

    // Events in the page's order and groups. names: theme sounds to try, in order
    readonly property var events: [
        { key: "notification", group: "Notifications", icon: "notifications", title: "Notifications", sub: "Messages and app alerts", names: ["message-new-instant", "message", "dialog-information"] },
        { key: "urgent", group: "Notifications", icon: "priority_high", title: "Urgent notifications", sub: "Critical alerts; also in Do not disturb", names: ["dialog-warning", "message-attention", "dialog-information"] },
        { key: "device", group: "Devices and network", icon: "usb", title: "Device connected / disconnected", sub: "USB and Bluetooth: receivers, phone, headphones…", names: ["device-added"], off: ["device-removed"], labels: ["Connected", "Disconnected"] },
        { key: "network", group: "Devices and network", icon: "wifi", title: "Network connected / lost", sub: "Wi-Fi or Ethernet goes up or down", names: ["network-connectivity-established"], off: ["network-connectivity-lost"], labels: ["Connected", "Lost"] },
        { key: "volume", group: "Feedback", icon: "volume_up", title: "Volume change", sub: "A short tick when you change the volume, so you hear the level", names: ["audio-volume-change"] },
        { key: "screenshot", group: "Feedback", icon: "screenshot_region", title: "Screenshot", sub: "Shutter sound when a capture is saved or copied", names: ["screen-capture", "camera-shutter"] },
        { key: "alarm", group: "Feedback", icon: "alarm", title: "Timer and alarm", sub: "When a pomodoro phase ends; also in Do not disturb", names: ["alarm-clock-elapsed", "bell"] },
        { key: "login", group: "Feedback", icon: "login", title: "Session start", sub: "Plays once when you log in", names: ["desktop-login", "service-login", "system-ready"] }
    ]
    readonly property int onCount: events.filter(e => cfg.events[e.key]).length

    // Installed themes: [{ id, name }] and their sounds: files[theme][name] = path (stereo/ and its subfolders, like
    // COSMIC's). Search order: the chosen one, freedesktop, ocean and the rest
    property var installed: []
    property var files: ({})
    readonly property var themeOrder: {
        const ids = installed.map(t => t.id);
        return [...new Set([cfg.theme, "freedesktop", "ocean", ...ids])].filter(id => ids.includes(id));
    }
    function themeName(id) { return installed.find(t => t.id === id)?.name ?? id; }
    function rescan() { scan.running = true; }
    Process {
        id: scan
        running: true
        command: ["sh", "-c", 'for d in "${XDG_DATA_HOME:-$HOME/.local/share}"/sounds/*/ /usr/share/sounds/*/; do [ -d "$d/stereo" ] || continue; t=$(basename "$d"); '
            + 'n=$(sed -n "s/^Name=//p" "$d/index.theme" 2>/dev/null | head -1); echo "T|$t|${n:-$t}"; '
            + 'find -L "$d/stereo" -maxdepth 2 -type f \\( -name "*.oga" -o -name "*.ogg" -o -name "*.wav" \\) -printf "F|$t|%f|%p\\n"; done']
        stdout: StdioCollector { onStreamFinished: {
            const themes = [], seen = new Set(), files = {};
            for (const l of text.split("\n")) {
                const [kind, id, name, path] = l.split("|");
                if (kind === "T" && !seen.has(id)) { seen.add(id); themes.push({ id, name: id === "freedesktop" ? "Freedesktop" : name }); }
                else if (kind === "F") {
                    const sound = name.replace(/\.(oga|ogg|wav)$/, "");
                    files[id] = files[id] ?? {};
                    files[id][sound] = files[id][sound] ?? path;   // ~/.local/share comes first
                }
            }
            root.files = files;
            root.installed = themes;
            if (root.sessionPending) root.runSessionStart();
        } }
    }

    // A sound's file: the first of `names` the chosen theme has; if it has none, the next theme.
    // { theme, name, path } or null if no theme has it
    function resolve(names) {
        for (const t of themeOrder)
            for (const n of names)
                if (files[t]?.[n]) return { theme: t, name: n, path: files[t][n] };
        return null;
    }
    function namesOf(key, off) { const e = events.find(e => e.key === key); return e ? (off && e.off ? e.off : e.names) : []; }
    function source(key, off) { return resolve(namesOf(key, off)); }
    // How many sounds (events and their variants) the chosen theme has, out of how many
    // (QML lists have no flatMap)
    readonly property var slots: {
        const out = [];
        for (const e of events) { out.push([e.key, false]); if (e.off) out.push([e.key, true]); }
        return out;
    }
    readonly property var coverage: ({ own: slots.filter(([k, o]) => source(k, o)?.theme === cfg.theme).length, total: slots.length })

    // An event's sound (off = the "disconnected"/"lost" variant), if it's on
    function play(key, off) {
        if (!cfg.enabled || !cfg.events[key]) return;
        playNames(namesOf(key, off), key);
    }
    function command(path, label) {
        return ["pw-play", "--media-role", "Notification", "--volume", String(cfg.volume),
            "-P", `{ node.name = shell-system-sound, application.name = "System sounds", media.name = "${label}" }`, path];
    }
    function playNames(names, label) { const f = resolve(names); if (f) playFile(f.path, label); }
    // Sound a notification carries (sound-file / sound-name hint)
    function playFile(path, label) { Quickshell.execDetached(command(path, label ?? "Notification")); }

    // Settings ▶: plays even if the event or all sounds are off. `previewing` = what's playing ("device", "device-off");
    // another click on the same one stops it
    property string previewing: ""
    property var next: null                  // { id, command } that starts when the current one ends
    // force: plays again even if it's the same (preview when changing volume or theme)
    function preview(key, off, force) {
        const id = key + (off ? "-off" : "");
        const f = source(key, off);
        if (!f) return;
        next = previewing === id && !force ? null : { id, command: command(f.path, key) };
        if (previewProc.running) previewProc.running = false;
        else startNext();
    }
    function startNext() {
        const n = next;
        next = null;
        previewing = n ? n.id : "";
        if (n) { previewProc.command = n.command; previewProc.running = true; }
    }
    function stopPreview() { next = null; previewProc.running = false; }
    Process { id: previewProc; onExited: root.startNext() }

    // Login: once per session (the mark lives in XDG_RUNTIME_DIR, cleared on logout);
    // reloading the shell doesn't repeat it
    // Called at shell startup, before the theme scan finishes: waits for the files
    property bool sessionPending: false
    function sessionStart() { sessionPending = true; if (installed.length > 0) runSessionStart(); }
    function runSessionStart() {
        sessionPending = false;
        const f = source("login");
        Quickshell.execDetached(["sh", "-c", 'f="${XDG_RUNTIME_DIR:-/tmp}/shell-session-sound"; [ -e "$f" ] && exit; : > "$f"; [ "$1" = 1 ] || exit; shift; exec "$@"',
            "_", cfg.enabled && cfg.events.login && f ? "1" : "0", ...(f ? command(f.path, "login") : [])]);
    }

    // ---------- events listened to here ----------
    // Nothing plays the first seconds: at shell startup everything "changes" (network, volume, Bluetooth)
    property bool ready: false
    Timer { running: true; interval: 5000; onTriggered: { root.wasOnline = root.online; root.ready = true; } }

    // Network: connected or not (Wi-Fi or cable). Waits a bit: switching networks drops and comes back right away
    readonly property bool online: Networking.devices.values.some(d => d.connected && (d.type === DeviceType.Wired || d.type === DeviceType.Wifi))
    property bool wasOnline: false
    onOnlineChanged: if (ready) netSettle.restart()
    Timer { id: netSettle; interval: 2000; onTriggered: if (root.online !== root.wasOnline) { root.wasOnline = root.online; root.play("network", !root.online); } }

    // Bluetooth devices (UsbDevices handles USB ones)
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() { if (root.ready) root.play("device", !modelData.connected); }
        }
    }

    // Volume tick: one when the change ends (dragging or the wheel don't repeat it). When the output changes its
    // saved volume doesn't count as a change
    property real sinkChangedAt: 0
    readonly property var sink: Audio.sink
    onSinkChanged: sinkChangedAt = Date.now()
    Connections {
        target: Audio
        function onVolumeChanged() {
            if (!root.ready || Date.now() - root.sinkChangedAt <= 1500) return;
            // Plays on the first step, without waiting; consecutive steps (wheel, held key) give one more on stop, at the final level
            if (volumeTick.running) volumeTick.again = true;
            else root.volumeSound();
            volumeTick.restart();
        }
    }
    function volumeSound() {
        const f = cfg.enabled && cfg.events.volume ? source("volume") : null;
        if (f) Quickshell.execDetached(command(f.path, "volume"));
    }
    Timer { id: volumeTick; property bool again: false; interval: 250; onTriggered: { if (again) root.volumeSound(); again = false; } }
}
