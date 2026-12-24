pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Configuración del shell. Vive fuera del repo (cada equipo la suya); si no existe se copia de config.default.json
// (la base del repo, en la misma carpeta) y, si tampoco hay base (el greeter), se crea con estos valores de fábrica.
Singleton {
    id: root
    readonly property alias options: adapter
    // XDG_CONFIG_HOME: el greeter (greeter.qml) la lee de /var/lib/greeter/shared/config
    // Ya se leyó config.json (o se creó con los valores de fábrica): antes de esto options tiene los de fábrica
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
        // Varios cambios seguidos (un preset, Reset) van en una sola escritura, y el aviso de nuestra propia
        // escritura no recarga: antes la recarga traía el archivo a medias y pisaba los valores ya puestos
        onFileChanged: if (!saveTimer.running && !ownWrite.running) reload()
        onAdapterUpdated: saveTimer.restart()
        onLoaded: root.ready = true
        // Falta (equipo nuevo, o se borró para volver a la base, aunque el shell esté abierto): no se reescribe lo que
        // había en memoria, se parte de config.default.json
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) seed.running = true; else root.ready = true; }

        JsonAdapter {
            id: adapter

            property JsonObject appearance: JsonObject {
                // Tamaño de toda la interfaz. 1.0 es el tamaño base; en monitores 2K grandes se ve
                // mejor más grande.
                property real scale: 1.2
                // Esquinas del shell: "sharp" | "desktop" | "round"
                property string corners: "desktop"
                // Opacidad de barra, sidebar y menús (0.5 – 1)
                property real opacity: 0.95
                // Esquinas redondeadas en los bordes de los monitores
                property bool screenCorners: false
                // Blur de Hyprland detrás de barra, sidebar y popups
                property bool blur: true
                // Claro de día y oscuro de noche: amanecer/atardecer del clima, o estas horas sin clima
                property bool autoMode: false
                property string lightFrom: "07:00"
                property string darkFrom: "19:00"
                property int screenCornerRadius: 18
                property string font: "Google Sans Flex"
                property string fontMono: "JetBrainsMono Nerd Font"
                // Últimos temas usados, el más reciente primero (Appearance → Color muestra 5)
                property list<string> recentThemes: []
                // Cursor del mouse (Appearance → Cursor): tema instalado, tamaño y versión zurda (tema + "-Right")
                property JsonObject cursor: JsonObject {
                    property string theme: "Bibata-Modern-Classic"
                    property int size: 24
                    property bool leftHanded: false
                    // Última variante usada en cada familia ({ "Bibata": "Bibata-Modern-Ice" }): al volver a esa familia
                    property var lastVariants: ({})
                }
            }

            property JsonObject bar: JsonObject {
                // Módulos por zona, en orden. Quitar uno de la lista lo oculta.
                property list<string> left: ["start", "workspaces", "app"]
                property list<string> center: ["resources", "clock", "media"]
                // Centrado de la zona del medio: "group" (todo el grupo) o el módulo que queda fijo en el centro
                property string centerAnchor: "group"
                property list<string> right: ["tray", "updates", "status", "notifications"]
                // Módulos apagados: siguen en su zona (conservan la posición) pero no se dibujan
                property list<string> hidden: []
                property int height: 38
                property int workspacesShown: 5
                // Ícono de la app principal de cada workspace: "color" | "mono"
                property string workspaceIcons: "color"
                // Al mantener Super: "corner" = el ícono baja a la esquina y se ve el número; "hide" = solo el número
                property string superIcons: "corner"
                // Al cambiar de workspace un come-puntos corre del anterior al nuevo (mockup 18, opción D)
                property bool workspaceChomper: true
                // "arch" | "spark" | "dot" | "grid" | ruta a una imagen
                property string startIcon: "arch"
                // Clic izquierdo / derecho del botón de inicio: "menu" | "launcher" | "overview" | "sidebar" | "none"
                property string startLeft: "menu"
                property string startRight: "launcher"
                // Nombre de la app: "class" | "classTitle"
                property string appName: "classTitle"
                property bool autoHide: false
                // "chip" | "icon" | "off"
                property string mediaMode: "chip"
                property bool resourcesShowValues: true
                // Mic y audio solo cuando están silenciados (false: siempre a la vista)
                property bool statusOnlyWhenMuted: true
                // "hug" (esquinas invertidas) | "flat" | "floating"
                property string style: "hug"
                property int cornerRadius: 14
                // Zonas de la barra donde un clic libre abre el sidebar y la rueda cambia el volumen:
                // "left" (todo lo que no es centro ni derecha) | "center" | "right"
                property list<string> sidebarZones: ["right"]
            }

            property JsonObject background: JsonObject {
                // Carpeta de fondos; vacío = la del fondo actual
                property string wallpaperDir: ""
                // Imágenes/GIF del escritorio: [{ id, path, screen ("" principal | "all" | nombre),
                // positions { "DP-2": [x, y] }, scale, opacity }]
                property var images: []
                // Apagado: no se muestra ninguna. Al prenderlo sin imágenes se agrega la de Paths.defaultGif
                property bool showImages: false
                property bool pauseImagesBehindWindows: true
                property JsonObject clock: JsonObject {
                    property bool enable: true
                    // "cookie" (reloj de agujas ondulado) | "digital" | "stacked" | "glass" | "words"
                    property string style: "cookie"
                    property bool showSeconds: true
                    property bool showDate: true
                    property bool showWeather: true
                    // Solo Glass: el próximo evento del calendario (hoy o mañana)
                    property bool showEvent: true
                    // Tamaño relativo (0.5–2)
                    property real size: 1
                    property int sides: 10
                    // Monitor donde va: "" = el principal (primero de Display → Orden), "all" = en todos, o un nombre
                    property string screen: ""
                    // Posición por monitor { "DP-2": [x, y] }, se guarda al arrastrarlo. Sin entrada: x/y de abajo
                    // (-1 = arriba a la derecha)
                    property var positions: ({})
                    property real x: -1
                    property real y: -1
                }
            }

            // Settings → Lighting (services/Lighting.qml). Apagado hasta que se prenda: nada corre ni se toca
            property JsonObject lighting: JsonObject {
                property bool enabled: false
                // Lo que muestra todo, salvo los dispositivos con look propio. fx: static | breathing | cycle |
                // rainbow | wallpaper | temp | spectrum | off
                property JsonObject scene: JsonObject {
                    property string fx: "wallpaper"
                    property string color: "#7aa2f7"
                    // Segundo color de los efectos que lo usan ("" = automático, como antes) y 3.º/4.º de Gradient
                    property string color2: ""
                    property var stops: []
                    property int brightness: 80
                    property int speed: 45
                }
                // { link | board | ram: { follow, fx, color } }; sin entrada = sigue la escena
                property var devices: ({})
                // Ventiladores por lado y dónde va cada uno de la cadena LINK: slots { "SERIAL:canal": "top-1" }
                property var layout: ({ top: 3, front: 3, rear: 1, bottom: 0, side: 0, slots: {} })
                // Velocidad de ventiladores y bomba LINK: Quiet | Balanced | Performance | Custom
                property string fans: "Balanced"
                // Curva de Custom sobre la temperatura del líquido: { fans: [[°C, %]…], pump: [[°C, %]…] }.
                // Vacía = la de Balanced. lighting.py le aplica los mínimos de seguridad
                property var customCurve: ({})
                // Alertas de temperatura (mockup 27 B). Cada nivel empieza cuando un sensor pasa su número durante
                // `hold` segundos (0 = ese sensor no lo dispara). actions: fans | lights | notify | notifySound | log | shutdown
                property JsonObject alerts: JsonObject {
                    property bool enabled: true
                    property int hysteresis: 5          // termina cuando todo está este tanto por debajo
                    property bool cumulative: true      // los niveles altos mantienen lo de los de abajo
                    property bool fixReadings: true     // lecturas imposibles del hub → reiniciar OpenLinkHub
                    property var levels: [
                        { name: "Warm", cpu: 90, gpu: 83, liquid: 45, hold: 30, actions: ["fans"] },
                        { name: "Hot", cpu: 96, gpu: 88, liquid: 52, hold: 30, actions: ["lights", "notify", "log"] },
                        { name: "Critical", cpu: 98, gpu: 92, liquid: 57, hold: 10, actions: ["log", "notifySound"] },
                        { name: "Emergency", cpu: 105, gpu: 97, liquid: 62, hold: 5, actions: ["shutdown"] }
                    ]
                }
                // Pantalla del AIO. mode: liquid | cpu | gpu | both | clock | image | off
                property JsonObject lcd: JsonObject {
                    property string mode: "liquid"
                    property int rotation: 0
                    property int brightness: 70
                    property string image: ""
                    // Encuadre de la imagen: { x, y, size, w, h } en píxeles del original (vacío = centro)
                    property var crop: ({})
                    // Parte del GIF que se usa: { start, len } en segundos (vacío = todo)
                    property var clip: ({})
                    // Copia de lo que quedó en la pantalla (lighting.py le da un nombre nuevo en cada subida)
                    property string shown: ""
                }
            }

            // Tu foto (Settings → Lock & login): picture = copia redonda 512 × 512 que usa el shell (png o gif);
            // source y crop = original y encuadre, para volver a ajustarla. gif: always | lock (solo se mueve al bloquear)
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

            // Overlay de widgets (Super+G). Dónde está cada widget va aparte, en ~/.local/state/shell/overlay.json
            property JsonObject overlay: JsonObject {
                property bool darken: true
                property bool zoomIn: true
                // Opacidad de los widgets fijados que dejan pasar los clics, con el overlay cerrado
                property real clickthroughOpacity: 0.8
                // Código de mira estilo Valorant
                property string crosshair: "0;P;d;1;0l;10;0o;2;1b;0"
                property string image: ""
                property real imageScale: 0.5
            }

            property JsonObject launcher: JsonObject {
                // Altura de la búsqueda: 0 = pegada bajo la barra, 1 = centrada en la pantalla
                property real position: 0.22
                property string webSearch: "https://www.google.com/search?q="
                property string terminal: "kitty"
                property int maxResults: 8
            }

            // Animaciones de Hyprland (Settings → Animations). Se escriben a
            // ~/.local/state/shell/hypr-animations.lua, que hyprland.lua carga al final.
            property JsonObject animations: JsonObject {
                property bool enabled: true
                // Punto de partida; elegir uno reescribe las duraciones de abajo: calm | default | snappy | off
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
                // Curva común de Hyprland y del shell: nombre del preset ("custom" si se editó a mano) y sus puntos
                property string curve: "emphasizedDecel"
                property list<real> curvePoints: [0.05, 0.7, 0.1, 1]
                property bool dimInactive: true
                property real dimStrength: 0.05
                // Velocidad de paneles y menús del shell en % (0 = sin animación)
                property int panelsSpeed: 100
                property bool reduceMotion: false
            }

            property JsonObject notifications: JsonObject {
                // ms que se ve un popup normal (las críticas se quedan)
                property int timeout: 5000
                // Popups a la vez en pantalla (1–5): con el máximo, la más vieja sale y queda solo en la lista
                property int maxPopups: 5
                // Con No molestar igual aparecen: "urgent" | "alarms" (+ alarmas) | "apps" (+ las apps permitidas)
                property string dndAllow: "apps"
                // Lo que igual aparece con No molestar, ¿suena? (urgentes y alarmas suenan siempre)
                property bool dndSound: false
                // Por app (clave = desktop entry o nombre): { popups, sound: "shell" | "none", dnd }; solo lo cambiado
                property var apps: ({})
            }

            property JsonObject osd: JsonObject {
                property int timeout: 1200
            }

            property JsonObject weather: JsonObject {
                property string city: "Palmira"
                property int refreshMinutes: 15
            }

            // Explain (Super+Shift+E): modelo de Claude Code y días que se guardan las respuestas (0 = siempre)
            property JsonObject translate: JsonObject {
                property string model: "haiku"
                // Cuenta de claude-swap (alias o email) con la que corre; vacío = el login activo
                property string account: ""
                property int keepDays: 30
            }

            property JsonObject sound: JsonObject {
                // Permitir volumen por encima de 100% (hasta 150%)
                property bool overAmplify: false
                // Cada salida recuerda su volumen y lo recupera al volver a ser la de por defecto
                property bool perDeviceVolume: false
                property var deviceVolumes: ({})
                // Sonidos del shell (Settings → Sound → System sounds)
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
                // Cámaras apagadas (vendor:product): el shell las vuelve a apagar al iniciar sesión o al reconectarlas
                property var disabled: []
                property bool showInBar: true
                property bool notify: true
                // fps fijos aunque haya poca luz (apaga exposure_dynamic_framerate de la cámara)
                property bool steadyFps: false
                // HDR de las cámaras que lo permiten (Razer Kiyo Pro): con HDR no pasan de 30 fps
                property bool hdr: false
                // Prueba en Settings
                property int testHeight: 1080
                property bool testMirror: true
                // Usos recientes que se ven en Settings → Camera (5, 10 o 15)
                property int historyShown: 10
            }

            property JsonObject media: JsonObject {
                // Reproductor del sidebar y de la ventana de la barra: "vinyl" | "spectrum" | "ambient"
                property string sidebarStyle: "vinyl"
                property string popupStyle: "spectrum"
                // Barritas de cava en el chip de la barra (si no, solo el disco que gira)
                property bool chipSpectrum: true
            }

            property JsonObject sidebar: JsonObject {
                // Botones rápidos del sidebar, en orden (catálogo en services/Toggles.qml)
                property list<string> tiles: ["wifi", "bluetooth", "idle", "volume", "mic", "darkMode", "dnd", "recognize", "power", "gameMode"]
                // Los que van anchos (media fila, con nombre y estado); el resto va chico (solo ícono)
                property list<string> wide: ["wifi", "bluetooth", "power", "gameMode"]
                // Temperatura de la luz nocturna (K)
                property int nightLightTemp: 4500
                // Tarjeta de abajo (calendario/tareas/timer) chica: más lugar para las notificaciones
                property bool bottomCompact: false
            }

            property JsonObject performance: JsonObject {
                // Anillos de la barra (RAM siempre)
                property bool showCpu: true
                property bool showGpu: true
                property bool showSwap: false
                // Velocidad de bajada y subida de la red
                property bool showNetwork: false
                // Popup con temperaturas, discos y totales de red al pasar el mouse
                property bool hoverDetails: true
                // GPU que sigue el anillo de la barra: "auto" (la NVIDIA si hay) | "nvidia" | "amd"
                property string barGpu: "auto"
                // Cómo se identifica cada anillo: "letter" (C, R, G adentro) | "icon" | "text" (CPU, RAM… al lado)
                property string ringLabels: "letter"
                // Anillos ocultos hasta que pasan su umbral de alerta
                property bool onlyOnWarn: false
                // % desde el que el anillo se pone rojo
                property int warnCpu: 85
                property int warnRam: 85
                property int warnGpu: 85
                property int pollMs: 3000
            }

            property JsonObject calendar: JsonObject {
                // Eventos de las cuentas de Evolution (Google, etc.)
                property bool notify: true
                property int notifyMinutes: 10
                property int syncMinutes: 10
                // Festivos de festivos.com.co (la API key va en el keyring, no acá)
                property bool holidays: true
                property string holidaysApiUrl: ""
                property int holidaysRefreshDays: 1
            }

            property JsonObject updates: JsonObject {
                // Avisar cuando el repo dotfiles tenga commits nuevos en GitHub (revisa cada 6 h)
                property bool repoNotify: false
            }
            // Settings → Disks: aviso cuando un disco empeora (services/DiskHealth.qml)
            property JsonObject disks: JsonObject {
                property bool warn: true
            }
            property JsonObject cleanup: JsonObject {
                // Aviso cuando lo seguro pasa de 20 GB o el disco queda con menos del 15% libre (a lo sumo semanal)
                property bool remind: true
                // off | weekly | monthly: limpia lo seguro que no pide contraseña al iniciar sesión, si toca
                property string auto: "monthly"
            }
        }
    }
}
