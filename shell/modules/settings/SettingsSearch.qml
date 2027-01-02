pragma ComponentBehavior: Bound
import QtQuick
import QtQml
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import "searchindex.js" as SearchIndex

// Settings search (Ctrl+F): searches the pages, each setting on each page (read from its file) and
// extra keywords. Picking one opens the page and highlights it (label: the row; section: its section).
Item {
    id: root
    property var pages: []
    readonly property bool active: input.activeFocus
    signal chosen(string key, string label, string section)
    height: Theme.s(36)

    function open() { input.forceActiveFocus(); input.selectAll(); }
    function close() { input.text = ""; input.focus = false; }

    // Each page's files (with the sections that live in their own file)
    readonly property var files: ({
        quick: ["QuickPage"], display: ["DisplayPage"], network: ["NetworkPage"], bluetooth: ["BluetoothSettingsPage"], sound: ["SoundPage"],
        "sound/sounds": ["SystemSoundsPage"], notifications: ["NotificationsPage"], camera: ["CameraPage"], apps: ["DefaultAppsPage"],
        lighting: ["LightingPage"], appearance: ["AppearancePage"], themes: ["ThemePicker", "ThemesPage"], bar: ["BarPage"], animations: ["AnimationsPage"],
        background: ["BackgroundPage"], keybinds: ["KeybindsPage"], interface: ["InterfacePage"], calendar: ["CalendarPage"],
        lock: ["LockPage"], services: ["ServicesPage"], monitor: ["MonitorPage"], performance: ["PerformancePage", "StartupSection"],
        disks: ["DiskHealthSection", "CleanupPage"], update: ["UpdatePage"], about: ["AboutPage"]
    })
    // { file: [{ label, description, section }] } as they're read; parsed gathers each page's
    property var parsedFiles: ({})
    // Read on the first use: with every opening of the window it cost a ~60 ms pause
    property bool used: false
    onActiveChanged: if (active) used = true
    readonly property var parsed: {
        const out = {};
        for (const key in files) out[key] = [].concat(...Array.from(files[key], f => parsedFiles[f] ?? []));
        return out;
    }
    Instantiator {
        asynchronous: true
        model: !root.used ? [] : [].concat(...Object.keys(root.files).map(k => Array.from(root.files[k])))
        delegate: FileView {
            required property string modelData
            path: Quickshell.shellPath("modules/settings/pages/" + modelData + ".qml")
            onLoaded: { const all = Object.assign({}, root.parsedFiles); all[modelData] = SearchIndex.parse(text()); root.parsedFiles = all; }
        }
    }

    // Extra keywords (synonyms) for a setting or section of the page, with its name as it appears.
    // Rows that aren't SettingRow (e.g. Fan speed) take a 4th field: the section to highlight
    readonly property var settings: [
        ["appearance", "Scale", "zoom size big small 2k interface size"],
        ["appearance", "Dark mode", "light theme"],
        ["appearance", "Cursor", "mouse pointer cursor theme arrow bibata breeze adwaita", "Cursor"],
        ["appearance", "Left-handed", "mouse cursor zurdo mirrored"],
        ["appearance", "Icons", "icon theme papirus breeze tela apps pack"],
        ["appearance", "Variant", "cursor color style accent flavor"],
        ["appearance", "Scheme", "palette tonal vibrant color scheme"],
        ["appearance", "Background blur", "blur glass transparency"],
        ["themes", "Theme", "color scheme palette accent dark light search gemstones tokyo night catppuccin gruvbox"],
        ["themes", "Transition", "theme animation circle glitch fade wipe dissolve wave blur reveal"],
        ["bar", "Layout", "bar modules left center right"],
        ["bar", "Icon", "start button arch logo"],
        ["bar", "Workspaces shown", "bubbles"],
        ["bar", "Chomper when switching", "pacman pac-man animation workspace eat dots"],
        ["bar", "Media", "music chip spectrum cava bars"],
        ["bar", "Height", "bar size"],
        ["bar", "Style", "bar hug inverted corners flat floating round"],
        ["bar", "Controls & volume zone", "sidebar right left center side click wheel volume open sidebar area range zones"],
        ["bar", "Center on", "center alignment middle module workspaces"],
        ["animations", "Windows", "window animations open close popin slide"],
        ["animations", "Switch", "workspace animation slide"],
        ["animations", "Preset", "animation speed calm snappy"],
        ["background", "Wallpaper", "background image built-in default space galaxy"],
        ["background", "Desktop clock", "widget cookie digital stacked glass words weather event size"],
        ["background", "Desktop images", "gif picture photo widget sticker"],
        ["background", "Default folder", "wallpapers directory pictures folder"],
        ["sound", "Output", "speakers headphones output device"],
        ["sound", "Input", "microphone mic input device level meter"],
        ["sound", "Volume mixer", "apps streams"],
        ["sound", "Per-device volume", "remember output level"],
        ["sound", "Equalizer", "eq bass vocal presets easyeffects"],
        ["camera", "Camera enabled", "webcam turn off disable camara apagar privacy"],
        ["camera", "Test", "webcam preview test 60 fps resolution mirror probar"],
        ["camera", "HDR", "60 fps backlight kiyo razer webcam"],
        ["camera", "Steady frame rate", "60 fps low light exposure dynamic framerate webcam"],
        ["camera", "Show in the bar while in use", "privacy indicator webcam camara uso"],
        ["camera", "Notify when it turns on", "privacy notification webcam camara aviso"],
        ["camera", "Recent use", "history webcam who used camara historial"],
        ["sound", "Noise suppression", "rnnoise mic microphone denoise"],
        ["network", "Wi-Fi", "wireless network hidden ssid"],
        ["network", "Ethernet", "wired cable lan"],
        ["network", "VPN", "tailscale wireguard proton"],
        ["network", "Connection editor", "static ip address dns gateway manual dhcp mtu mac metered"],
        ["bluetooth", "Paired devices", "bluetooth devices pair connect headphones controller"],
        ["bluetooth", "Visible to other devices", "discoverable"],
        ["bluetooth", "Start at a fixed volume", "headphones volume on connect"],
        ["performance", "Ring labels", "icons text cpu ram gpu"],
        ["performance", "Only on warning", "hide rings alert threshold"],
        ["performance", "Startup", "boot time slow bios grub menu wait swap docker services systemd-analyze"],
        ["performance", "Hover details", "temperature disks network totals popup"],
        ["display", "Main monitor", "primary screen order"],
        ["display", "Workspaces per monitor", "workspace count each monitor"],
        ["display", "Cycle workspaces", "wrap circular loop rotation"],
        ["display", "FreeSync (VRR)", "vrr variable refresh rate adaptive sync"],
        ["display", "Arrangement", "monitor layout position drag arrange"],
        ["display", "Resolution and refresh rate", "monitor mode hz"],
        ["display", "Scale", "monitor zoom hidpi fractional"],
        ["display", "HDR (experimental)", "hdr 10 bit color brightness"],
        ["display", "On", "turn a monitor off disable enable"],
        ["quick", "Controls buttons", "sidebar toggles tiles order reorder edit"],
        ["quick", "Power profile", "performance balanced saver"],
        ["quick", "Game mode", "gaming"],
        ["quick", "Do not disturb", "notifications dnd"],
        ["quick", "Keep awake", "idle inhibit"],
        ["keybinds", "Keyboard shortcuts", "keys cheatsheet keybinds", "Window"],
        ["interface", "Web search", "google search engine"],
        ["interface", "Style", "sidebar card bar player music player style media vinyl spectrum cava ambient visualizer"],
        ["interface", "Terminal", "kitty"],
        ["interface", "On-screen display", "volume popup osd"],
        ["interface", "Position", "search launcher height center"],
        ["notifications", "Popup duration", "notification timeout seconds"],
        ["notifications", "Do not disturb", "dnd silence quiet mute notifications"],
        ["notifications", "During Do not disturb, still show", "dnd urgent alarms allowed apps"],
        ["notifications", "Sound during Do not disturb", "dnd sound silent"],
        ["notifications", "Apps", "notifications by app discord telegram popups per app sound"],
        ["sound/sounds", "System sounds", "sounds beep tick volume change notification sound theme ocean freedesktop shutter usb connected"],
        ["interface", "Game bar", "super g overlay widgets pinned pieces gaming"],
        ["interface", "Crosshair code", "crosshair valorant mira"],
        ["interface", "Floating image", "gif picture overlay"],
        ["lock", "Your picture", "avatar photo user profile picture gif face image account"],
        ["lock", "Fingerprint", "fprint unlock"],
        ["lock", "Unlock keyring", "gnome keyring"],
        ["lock", "Preview", "preview lock screen test"],
        ["services", "City", "weather location"],
        ["services", "Translate", "translate explain english spanish comic manga manhwa claude model cache saved answers super shift e"],
        ["services", "Claude accounts", "claude accounts cswap claude-swap add login alias usage limit switch work personal"],
        ["calendar", "New Year fireworks", "holidays january midnight celebration"],
        ["calendar", "API key", "holidays festivos keyring token"],
        ["disks", "Health", "disk drive smart nvme ssd failing errors wear life warn"],
        ["disks", "Clean", "disk space free junk cache pacman paccache paru yay mise docker trash coredump journal logs orphans", "Cleanup"],
        ["disks", "Keep it clean", "remind automatic monthly weekly schedule trim package cache hook"],
        ["update", "System packages", "pacman paru aur upgrade sudo news pacnew"],
        ["update", "Notify me", "new dotfiles commits github repo pull other computer"],
        ["monitor", "CPU", "usage per core processor threads temperature frequency load governor"],
        ["monitor", "Memory", "ram zram swap usage compression cache"],
        ["monitor", "GPU", "nvidia amd graphics card vram temperature power"],
        ["monitor", "Disks", "disk activity read write nvme ssd space partitions"],
        ["monitor", "Network", "traffic download upload bandwidth ethernet"],
        ["monitor", "Processes", "task manager apps kill end htop top"],
        ["lighting", "Lights", "on off rgb leds lighting openrgb openlinkhub corsair asus aura", "Scene"],
        ["lighting", "Scene", "effect color brightness rgb wallpaper rainbow breathing static fans"],
        ["lighting", "Fan speed", "quiet balanced performance rpm pump fans cooling noise", "Devices"],
        ["lighting", "Own look", "device follow scene ram memory board motherboard color", "Devices"],
        ["lighting", "Layout", "fans case top front rear position order identify link chain find"],
        ["lighting", "Cooler screen", "aio lcd pump display gif image liquid temperature"],
        ["lighting", "Colors", "second color two colors gradient pairs split fade music synthwave", "Scene"],
        ["lighting", "Temperature alerts", "heat hot cpu gpu liquid fans max red shutdown log alarm overheat"],
        ["lighting", "Setup", "install openrgb openlinkhub i2c memory polkit"],
        ["apps", "Web browser", "default browser links http", "Main apps"],
        ["apps", "File manager", "default folders dolphin", "Main apps"],
        ["apps", "Image viewer", "default images png jpg photos", "Media and documents"],
        ["apps", "Video player", "default videos mp4 mkv mpv", "Media and documents"],
        ["apps", "PDF viewer", "default documents pdf", "Media and documents"],
        ["apps", "Open with by file type", "mime extension mimeapps xdg-mime associations", "By file type"],
        ["about", "Credits", "version end-4"],
        ["about", "Hardware", "cpu gpu kernel distro arch motherboard monitors system"]
    ]

    // { key, icon, name, where, label, section, place, extra }: pages, what was read from each page and the keywords
    // Sub-pages: searched like the others and named "Parent › Sub-page"
    readonly property var subPages: [{ key: "sound/sounds", icon: "notifications_active", title: "Sound › System sounds", sub: "sounds" }]
    readonly property var entries: {
        const all = [...pages, ...subPages];
        const out = all.map(p => ({ key: p.key, icon: p.icon, name: p.title.split(" › ").pop(), where: p.key.includes("/") ? p.title : "Page", label: "", section: "", place: "", extra: p.sub }));
        for (const p of all) {
            for (const e of parsed[p.key] ?? []) {
                const name = e.label || e.section;
                out.push({ key: p.key, icon: p.icon, name, where: e.label && e.section ? `${p.title} › ${e.section}` : p.title,
                    label: e.label, section: e.section, place: p.title + " " + e.section, extra: e.description });
            }
        }
        // Keywords are added to the setting with that name; if it's not on the page, a separate entry
        for (const [key, name, kw, section] of settings) {
            const same = out.find(e => e.key === key && e.name.toLowerCase() === name.toLowerCase());
            if (same) { same.extra += " " + kw; continue; }
            const p = all.find(x => x.key === key);
            out.push({ key, icon: p?.icon ?? "settings", name, where: section ? `${p?.title ?? ""} › ${section}` : p?.title ?? "",
                label: name, section: section ?? name, place: (p?.title ?? "") + " " + (section ?? ""), extra: kw });
        }
        return out;
    }
    readonly property var results: {
        const q = input.text.trim();
        if (!q) return [];
        return entries.map((e, i) => ({ e, i, score: SearchIndex.score(q, e) })).filter(r => r.score > 0)
            .sort((a, b) => b.score - a.score || a.i - b.i).slice(0, 8).map(r => r.e);
    }
    function pick(r) { root.chosen(r.key, r.label, r.section); root.close(); }
    property int current: 0
    onResultsChanged: current = 0

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusControl
        color: Theme.layer1
        border.width: 1
        border.color: input.activeFocus ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.5) : Theme.line
        Icon { id: ic; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.textDim; size: Theme.s(18) }
        TextInput {
            id: input
            anchors { left: ic.right; leftMargin: Theme.s(8); right: kbd.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            color: Theme.textHi
            font.family: Theme.font
            font.pixelSize: Theme.s(13)
            clip: true
            Keys.onPressed: e => {
                const n = root.results.length;
                if (e.key === Qt.Key_Down && n) root.current = (root.current + 1) % n;
                else if (e.key === Qt.Key_Up && n) root.current = (root.current - 1 + n) % n;
                else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && n) root.pick(root.results[root.current]);
                else if (e.key === Qt.Key_Escape) root.close();
                else return;
                e.accepted = true;
            }
        }
        Label { anchors { left: input.left; verticalCenter: parent.verticalCenter }
            visible: !input.text; text: "Find a setting"; color: Theme.textDim }
        Rectangle {
            id: kbd
            anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            width: kbdLabel.implicitWidth + Theme.s(10); height: Theme.s(20); radius: Theme.radiusSmall
            color: Theme.layer3
            Label { id: kbdLabel; anchors.centerIn: parent; text: "Ctrl F"; font.pixelSize: Theme.s(11); color: Theme.textDim; font.family: Theme.fontMono }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: root.open() }
    }

    // Resultados
    Rectangle {
        y: parent.height + Theme.s(6)
        z: 100
        width: parent.width
        height: list.contentHeight + Theme.s(8)
        visible: root.active && root.results.length > 0
        radius: Theme.radiusCard
        color: Theme.layer2
        border.width: 1; border.color: Theme.line
        ListView {
            id: list
            anchors { fill: parent; margins: Theme.s(4) }
            interactive: false
            model: root.results
            delegate: Rectangle {
                id: res
                required property var modelData
                required property int index
                width: list.width; height: Theme.s(46)
                radius: Theme.radiusControl
                color: index === root.current ? Theme.layer4 : "transparent"
                Icon { id: ri; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: res.modelData.icon; color: Theme.primary; size: Theme.s(18) }
                // Name and, below, where it is (page › section)
                Column {
                    anchors { left: ri.right; leftMargin: Theme.s(10); right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    spacing: Theme.s(1)
                    Label { width: parent.width; text: res.modelData.name; color: Theme.textHi; elide: Text.ElideRight }
                    Label { width: parent.width; text: res.modelData.where; color: Theme.textDim; font.pixelSize: Theme.s(11); elide: Text.ElideRight }
                }
                MouseArea {
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onEntered: root.current = res.index
                    onClicked: root.pick(res.modelData)
                }
            }
        }
    }
}
