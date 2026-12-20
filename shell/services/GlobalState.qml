pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Estado de la interfaz compartido entre módulos, y los atajos globales que lo cambian
// (mismos nombres que el shell actual, así los keybinds no cambian).
Singleton {
    id: root
    property bool sidebarOpen: false
    property bool doNotDisturb: false
    property bool barVisible: true
    // Ventanas que se pueden usar con el sidebar abierto sin que se cierre (entran en su focus grab): la barra,
    // para que la rueda (volumen) siga andando, y los popups de notificaciones, para cerrarlos o usar sus botones
    property list<QtObject> grabWindows: []
    property bool superHeld: false          // números en las burbujas mientras se mantiene Super
    // Settings → Bar resalta en la barra la zona de clic/rueda del lado derecho mientras se ajusta
    property bool previewSidebarArea: false
    // Al cerrar Settings: se apaga la vista previa de la zona del sidebar y vuelve al inicio (abrirla de nuevo con
    // Super+I no debe caer en la última página que pidió alguien, p. ej. System monitor desde la barra)
    onSettingsOpenChanged: if (!settingsOpen) { previewSidebarArea = false; settingsPage = ""; }
    property bool mediaOpen: false          // Super+M
    property bool sessionOpen: false        // Ctrl+Alt+Supr
    property bool wallpaperSelectorOpen: false   // Super+Ctrl+T
    property string wallpaperTarget: ""     // Settings → Background: monitor al que se aplica ("" = todos)
    property bool settingsOpen: false
    property bool lockPreview: false        // pantalla de bloqueo de muestra, sin bloquear
    property string settingsPage: ""
    signal settingsRaise()
    // Bloquear ya (modules/lock/Lock.qml), sin pasar por loginctl → hypridle: si hypridle está pausado
    // (pantalla completa, Keep awake) esa vuelta no llega y el botón Lock no hacía nada
    signal lockRequested()
    function openSettings(page) { settingsPage = page ?? ""; settingsOpen = true; settingsRaise(); }
    // Ir a otra página desde adentro de Settings (sub-páginas: "sound/sounds", "notifications/app/<app>")
    signal settingsNavigate(string page)
    // Ventana emergente abierta dentro de Settings (Esc la cierra a ella primero)
    property var settingsModal: null
    // Ventana de calendario, en un día ("YYYY-MM-DD"; vacío = hoy) y una sección (day | upcoming | weather)
    property bool calendarOpen: false
    property string calendarDay: ""
    property string calendarPanel: "day"
    signal calendarRaise()
    function openCalendar(day, panel) { calendarDay = day ?? ""; calendarPanel = panel || "day"; calendarOpen = true; calendarRaise(); }

    // Desde la terminal: qs -p <shell> ipc call sidebar toggle
    IpcHandler {
        target: "sidebar"
        function toggle(): void { root.sidebarOpen = !root.sidebarOpen; }
        function open(): void { root.sidebarOpen = true; }
        function close(): void { root.sidebarOpen = false; }
    }

    GlobalShortcut { name: "sidebarRightToggle"; description: "Toggle right sidebar"; onPressed: root.sidebarOpen = !root.sidebarOpen }
    GlobalShortcut { name: "sidebarRightOpen"; onPressed: root.sidebarOpen = true }
    GlobalShortcut { name: "sidebarRightClose"; onPressed: root.sidebarOpen = false }
}
