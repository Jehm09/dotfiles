//@ pragma UseQApplication
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
// La variable de arriba hace rápida la rueda en todo lo que se desplaza (Settings, listas), como en el
// shell de end-4. Se lee al arrancar: cambiarla necesita reiniciar el shell, no alcanza con recargar.
import QtQuick
import Quickshell
import qs.services
import qs.modules
import qs.modules.background
import qs.modules.calendar
import qs.modules.bar
import qs.modules.launcher
import qs.modules.lock
import qs.modules.media
import qs.modules.notifications
import qs.modules.osd
import qs.modules.overlay
import qs.modules.polkit
import qs.modules.region
import qs.modules.session
import qs.modules.settings
import qs.modules.sharePicker
import qs.modules.sidebar
import qs.modules.thermal
import qs.modules.themeTransition
import qs.modules.wallpaperSelector

ShellRoot {
    // Reglas de Hyprland que dependen de Settings; luces RGB como quedaron (si estaban prendidas); copia para el greeter; aviso de commits nuevos del repo; aviso al conectar USB; sonido de inicio de sesión (una vez por sesión)
    Component.onCompleted: { SessionClaim.run(); HyprBlur.apply(); HyprAnimations.ensure(); Wallpapers.ensureDefault(); Lighting.boot(); GreeterSync.load(); ShellRepo.load(); Cleanup.load(); DiskHealth.load(); UsbDevices.start(); SystemSounds.sessionStart(); BluetoothReconnect.start(); }
    Shortcuts {}
    Background {}
    ScreenCorners {}
    Bar {}
    NotificationPopups {}
    Sidebar {}
    Launcher {}
    MediaPopup {}
    Osd {}
    Overlay {}
    SessionMenu {}
    ThermalCountdown {}
    SettingsWindow {}
    CalendarWindow {}
    RegionSelector {}
    RecordingFrame {}
    ExplainPopup {}
    Lock {}
    PolkitDialog {}
    SharePicker {}
    ThemeTransition {}
    WallpaperSelector {}
}
