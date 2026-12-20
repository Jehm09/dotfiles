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
    // Ventanas de la barra: el sidebar las deja fuera de su focus grab para que la rueda (volumen) siga andando
    property list<QtObject> barWindows: []
    property bool superHeld: false          // números en las burbujas mientras se mantiene Super
    // Cuándo se soltó Super después de mostrar los números: ese soltar no abre el launcher
    property real superPeekEnd: 0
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
    function openSettings(page) { settingsPage = page ?? ""; settingsOpen = true; settingsRaise(); }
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
