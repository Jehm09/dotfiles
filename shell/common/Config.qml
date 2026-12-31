pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shell settings. They live outside the repo (one per machine); if missing they're copied from config.default.json
// (the repo's base, in the same folder) and, without a base either (the greeter), created with these defaults.
Singleton {
    id: root
    readonly property alias options: adapter
    // XDG_CONFIG_HOME: the greeter (greeter.qml) reads it from /var/lib/greeter/shared/config
    // config.json was read (or created with defaults): before this, options holds the defaults
    property bool ready: false
    readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/settings/shell/config.json"

    Timer { id: saveTimer; interval: 100; onTriggered: { file.writeAdapter(); ownWrite.restart(); } }
    Timer { id: ownWrite; interval: 600 }
    Process {
        id: seed
        command: ["bash", "-c", '[ -e "$2" ] || cp "$1" "$2"', "_", root.path.replace(/config\.json$/, "config.default.json"), root.path]
        onExited: code => { if (code === 0) file.reload(); else { file.writeAdapter(); root.ready = true; } }
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        // Several quick changes (a preset, Reset) go in a single write, and the notice from our own write
        // doesn't reload: the reload used to bring a half-written file and clobber values already set
        onFileChanged: if (!saveTimer.running && !ownWrite.running) reload()
        onAdapterUpdated: saveTimer.restart()
        onLoaded: root.ready = true
        // Missing (new machine, or deleted to go back to the base, even with the shell open): what was in memory
        // isn't rewritten, it starts from config.default.json
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) seed.running = true; else root.ready = true; }

        JsonAdapter {
            id: adapter

            property JsonObject appearance: JsonObject {
                // Size of the whole UI. 1.0 is the base size; on large 2K monitors it looks
                // better bigger.
                property real scale: 1.2
                // Shell corners: "sharp" | "desktop" | "round"
                property string corners: "desktop"
                // Opacity of bar, sidebar and menus (0.5 – 1)
                property real opacity: 0.95
                // Rounded corners at the monitor edges
                property bool screenCorners: false
                // Hyprland blur behind bar, sidebar and popups
                property bool blur: true
                // Light by day and dark at night: sunrise/sunset from the weather, or these hours without weather
                property bool autoMode: false
                property string lightFrom: "07:00"
                property string darkFrom: "19:00"
                property int screenCornerRadius: 18
                property string font: "Google Sans Flex"
                property string fontMono: "JetBrainsMono Nerd Font"
                // Recently used themes, most recent first (Appearance → Color shows 5)
                property list<string> recentThemes: []
                // Mouse cursor (Appearance → Cursor): installed theme, size and left-handed version (theme + "-Right")
                property JsonObject cursor: JsonObject {
                    property string theme: "Bibata-Modern-Classic"
                    property int size: 24
                    property bool leftHanded: false
                    // Last variant used in each family ({ "Bibata": "Bibata-Modern-Ice" }): going back to that family
                    property var lastVariants: ({})
                }
            }

            property JsonObject bar: JsonObject {
                // Modules per zone, in order. Removing one from the list hides it.
                property list<string> left: ["start", "workspaces", "app"]
                property list<string> center: ["resources", "clock", "media"]
                // Centering of the middle zone: "group" (the whole group) or the module pinned to the center
                property string centerAnchor: "group"
                property list<string> right: ["tray", "updates", "status", "notifications"]
                // Disabled modules: they stay in their zone (keep their position) but aren't drawn
                property list<string> hidden: []
                property int height: 38
                property int workspacesShown: 5
                // Icon of each workspace's main app: "color" | "mono"
                property string workspaceIcons: "color"
                // Holding Super: "corner" = the icon drops to the corner and the number shows; "hide" = number only
                property string superIcons: "corner"
                // When switching workspaces a dot-eater runs from the previous one to the new one
                property bool workspaceChomper: true
                // "arch" | "spark" | "dot" | "grid" | path to an image
                property string startIcon: "arch"
                // Start button left / right click: "menu" | "launcher" | "overview" | "sidebar" | "none"
                property string startLeft: "menu"
                property string startRight: "launcher"
                // App name: "class" | "classTitle"
                property string appName: "classTitle"
                property bool autoHide: false
                // "chip" | "icon" | "off"
                property string mediaMode: "chip"
                property bool resourcesShowValues: true
                // Mic and audio only when muted (false: always visible)
                property bool statusOnlyWhenMuted: true
                // "hug" (esquinas invertidas) | "flat" | "floating"
                property string style: "hug"
                property int cornerRadius: 14
                // Bar zones where a free click opens the sidebar and the wheel changes volume:
                // "left" (everything that isn't center or right) | "center" | "right"
                property list<string> sidebarZones: ["right"]
            }

            property JsonObject background: JsonObject {
                // Wallpaper folder; empty = the current wallpaper's
                property string wallpaperDir: ""
                // Desktop images/GIFs: [{ id, path, screen ("" main | "all" | name),
                // positions { "DP-2": [x, y] }, scale, opacity }]
                property var images: []
                // Off: none are shown. Turning it on with no images adds Paths.defaultGif
                property bool showImages: false
                property bool pauseImagesBehindWindows: true
                property JsonObject clock: JsonObject {
                    property bool enable: true
                    // "cookie" (wavy analog clock) | "digital" | "stacked" | "glass" | "words"
                    property string style: "cookie"
                    property bool showSeconds: true
                    property bool showDate: true
                    property bool showWeather: true
                    // Glass only: the next calendar event (today or tomorrow)
                    property bool showEvent: true
                    // Relative size (0.5–2)
                    property real size: 1
                    property int sides: 10
                    // Monitor it goes on: "" = the main one (first in Display → Order), "all" = every one, or a name
                    property string screen: ""
                    // Position per monitor { "DP-2": [x, y] }, saved when dragged. Without an entry: x/y below
                    // (-1 = top right)
                    property var positions: ({})
                    property real x: -1
                    property real y: -1
                }
            }

            // Settings → Lighting (services/Lighting.qml). Off until turned on: nothing runs or gets touched
            property JsonObject lighting: JsonObject {
                property bool enabled: false
                // What everything shows, except devices with their own look. fx: static | breathing | cycle |
                // rainbow | wallpaper | temp | spectrum | off
                property JsonObject scene: JsonObject {
                    property string fx: "wallpaper"
                    property string color: "#7aa2f7"
                    // Second color for the effects that use it ("" = automatic) and 3rd/4th for Gradient
                    property string color2: ""
                    property var stops: []
                    property int brightness: 80
                    property int speed: 45
                }
                // { link | board | ram: { follow, fx, color } }; without an entry = follows the scene
                property var devices: ({})
                // Fans per side and where each one of the LINK chain goes: slots { "SERIAL:channel": "top-1" }
                property var layout: ({ top: 3, front: 3, rear: 1, bottom: 0, side: 0, slots: {} })
                // LINK fan and pump speed: Quiet | Balanced | Performance | Custom
                property string fans: "Balanced"
                // Custom curve over liquid temperature: { fans: [[°C, %]…], pump: [[°C, %]…] }.
                // Empty = Balanced's. lighting.py applies the safety minimums to it
                property var customCurve: ({})
                // Temperature alerts. Each level starts when a sensor passes its number for
                // `hold` seconds (0 = that sensor doesn't trigger it). actions: fans | lights | notify | notifySound | log | shutdown
                property JsonObject alerts: JsonObject {
                    property bool enabled: true
                    property int hysteresis: 5          // ends when everything is this much below
                    property bool cumulative: true      // higher levels keep what the lower ones do
                    property bool fixReadings: true     // impossible hub readings → restart OpenLinkHub
                    property var levels: [
                        { name: "Warm", cpu: 90, gpu: 83, liquid: 45, hold: 30, actions: ["fans"] },
                        { name: "Hot", cpu: 96, gpu: 88, liquid: 52, hold: 30, actions: ["lights", "notify", "log"] },
                        { name: "Critical", cpu: 98, gpu: 92, liquid: 57, hold: 10, actions: ["log", "notifySound"] },
                        { name: "Emergency", cpu: 105, gpu: 97, liquid: 62, hold: 5, actions: ["shutdown"] }
                    ]
                }
                // AIO screen. mode: liquid | cpu | gpu | both | clock | image | off
                property JsonObject lcd: JsonObject {
                    property string mode: "liquid"
                    property int rotation: 0
                    property int brightness: 70
                    property string image: ""
                    // Image framing: { x, y, size, w, h } in original pixels (empty = center)
                    property var crop: ({})
                    // Part of the GIF used: { start, len } in seconds (empty = all)
                    property var clip: ({})
                    // Copy of what ended up on the screen (lighting.py gives it a new name on each upload)
                    property string shown: ""
                }
            }

            // Your picture (Settings → Lock & login): picture = round 512 × 512 copy the shell uses (png or gif);
            // source and crop = original and framing, to adjust it again. gif: always | lock (only moves when locked)
            property JsonObject user: JsonObject {
                property string picture: ""
                property string source: ""
                property var crop: ({})
                property string gif: "always"
            }

            property JsonObject lock: JsonObject {
                property bool fingerprint: true
                property bool unlockKeyring: true
                property bool blur: true
            }

            // Game bar (Super+G). Where each piece is goes apart, in ~/.local/state/shell/overlay.json
            property JsonObject overlay: JsonObject {
                property bool darken: true
                // Opacity of pinned click-through panels, with the bar closed
                property real clickthroughOpacity: 0.8
                // Valorant-style crosshair code
                property string crosshair: "0;P;d;1;0l;10;0o;2;1b;0"
                property string image: ""
                property real imageScale: 0.5
            }

            property JsonObject launcher: JsonObject {
                // Search height: 0 = right under the bar, 1 = centered on screen
                property real position: 0.22
                property string webSearch: "https://www.google.com/search?q="
                property string terminal: "kitty"
                property int maxResults: 8
            }

            // Hyprland animations (Settings → Animations). Written to
            // ~/.local/state/shell/hypr-animations.lua, which hyprland.lua loads last.
            property JsonObject animations: JsonObject {
                property bool enabled: true
                // Starting point; picking one rewrites the durations below: calm | default | snappy | off
                property string preset: "default"
                property string windowsIn: "popin"       // popin | slide | fade
                property int windowsInMs: 300
                property string windowsOut: "popin"
                property int windowsOutMs: 200
                property string windowsMove: "slide"     // slide | off
                property int windowsMoveMs: 300
                property string workspaces: "slide"      // slide | slidevert | fade | slidefade
                property int workspacesMs: 700
                property string scratchpad: "top"        // top | fade
                // Curve shared by Hyprland and the shell: preset name ("custom" if edited by hand) and its points
                property string curve: "emphasizedDecel"
                property list<real> curvePoints: [0.05, 0.7, 0.1, 1]
                property bool dimInactive: true
                property real dimStrength: 0.05
                // Speed of the shell's panels and menus in % (0 = no animation)
                property int panelsSpeed: 100
                property bool reduceMotion: false
            }

            property JsonObject notifications: JsonObject {
                // ms a normal popup stays visible (critical ones stay)
                property int timeout: 5000
                // Popups on screen at once (1–5): at the max, the oldest leaves and stays only in the list
                property int maxPopups: 5
                // Shown even with Do not disturb: "urgent" | "alarms" (+ alarms) | "apps" (+ allowed apps)
                property string dndAllow: "apps"
                // Does what still shows under Do not disturb make a sound? (urgent ones and alarms always do)
                property bool dndSound: false
                // Per app (key = desktop entry or name): { popups, sound: "shell" | "none", dnd }; only what changed
                property var apps: ({})
            }

            property JsonObject osd: JsonObject {
                property int timeout: 1200
            }

            property JsonObject weather: JsonObject {
                property string city: "Palmira"
                property int refreshMinutes: 15
            }

            // Explain (Super+Shift+E): Claude Code model and days answers are kept (0 = forever)
            property JsonObject translate: JsonObject {
                property string model: "haiku"
                // claude-swap account (alias or email) it runs with; empty = the active login
                property string account: ""
                property int keepDays: 30
            }

            property JsonObject sound: JsonObject {
                // Allow volume above 100% (up to 150%)
                property bool overAmplify: false
                // Each output remembers its volume and restores it when it becomes the default again
                property bool perDeviceVolume: false
                property var deviceVolumes: ({})
                // Shell sounds (Settings → Sound → System sounds)
                property JsonObject system: JsonObject {
                    property bool enabled: true
                    property real volume: 0.6
                    property string theme: "ocean"      // ocean | freedesktop
                    property JsonObject events: JsonObject {
                        property bool notification: true
                        property bool urgent: true
                        property bool device: true
                        property bool network: false
                        property bool volume: true
                        property bool screenshot: true
                        property bool alarm: true
                        property bool login: false
                    }
                }
            }

            property JsonObject camera: JsonObject {
                // Turned-off cameras (vendor:product): the shell turns them off again at login or on reconnect
                property var disabled: []
                property bool showInBar: true
                property bool notify: true
                // Steady fps even in low light (turns off the camera's exposure_dynamic_framerate)
                property bool steadyFps: false
                // HDR on cameras that support it (Razer Kiyo Pro): with HDR they top out at 30 fps
                property bool hdr: false
                // Test in Settings
                property int testHeight: 1080
                property bool testMirror: true
                // Recent uses shown in Settings → Camera (5, 10 or 15)
                property int historyShown: 10
            }

            property JsonObject media: JsonObject {
                // Sidebar and bar window player: "vinyl" | "spectrum" | "ambient"
                property string sidebarStyle: "vinyl"
                property string popupStyle: "spectrum"
                // cava bars in the bar chip (otherwise only the spinning disc)
                property bool chipSpectrum: true
            }

            property JsonObject sidebar: JsonObject {
                // Sidebar quick buttons, in order (catalog in services/Toggles.qml)
                property list<string> tiles: ["wifi", "bluetooth", "idle", "volume", "mic", "darkMode", "dnd", "recognize", "power", "gameMode"]
                // The wide ones (half row, with name and state); the rest are small (icon only)
                property list<string> wide: ["wifi", "bluetooth", "power", "gameMode"]
                // Night light temperature (K)
                property int nightLightTemp: 4500
                // Unfolded islands: every quick button (and the mic), and the calendar/tasks/timers
                property bool tilesExpanded: false
                property bool dateExpanded: false
            }

            property JsonObject performance: JsonObject {
                // Bar rings (RAM always)
                property bool showCpu: true
                property bool showGpu: true
                property bool showSwap: false
                // Network down and up speed
                property bool showNetwork: false
                // Popup with temperatures, disks and network totals on hover
                property bool hoverDetails: true
                // GPU the bar ring follows: "auto" (NVIDIA if present) | "nvidia" | "amd"
                property string barGpu: "auto"
                // How each ring is labeled: "letter" (C, R, G inside) | "icon" | "text" (CPU, RAM… beside it)
                property string ringLabels: "letter"
                // Rings hidden until they pass their alert threshold
                property bool onlyOnWarn: false
                // % from which the ring turns red
                property int warnCpu: 85
                property int warnRam: 85
                property int warnGpu: 85
                property int pollMs: 3000
            }

            property JsonObject calendar: JsonObject {
                // Events from Evolution accounts (Google, etc.)
                property bool notify: true
                property int notifyMinutes: 10
                property int syncMinutes: 10
                // Holidays from festivos.com.co (the API key goes in the keyring, not here)
                property bool holidays: true
                property string holidaysApiUrl: ""
                property int holidaysRefreshDays: 1
            }

            property JsonObject updates: JsonObject {
                // Notify when the dotfiles repo has new commits on GitHub (checks every 6 h)
                property bool repoNotify: false
            }
            // Settings → Disks: notice when a disk gets worse (services/DiskHealth.qml)
            property JsonObject disks: JsonObject {
                property bool warn: true
            }
            property JsonObject cleanup: JsonObject {
                // Notice when the safe items pass 20 GB or the disk has less than 15% free (at most weekly)
                property bool remind: true
                // off | weekly | monthly: cleans the safe items that need no password at login, when due
                property string auto: "monthly"
            }
        }
    }
}
