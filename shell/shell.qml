//@ pragma UseQApplication
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
// The variable above makes the wheel fast in everything that scrolls (Settings, lists), as in the
// end-4 shell. Read at startup: changing it needs a shell restart, a reload isn't enough.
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
    // Hyprland rules that depend on Settings; RGB lights as they were (if on); copy for the greeter; new repo commits notice; USB plug notice; login sound (once per session)
    Component.onCompleted: { SessionClaim.run(); HyprBlur.apply(); HyprAnimations.ensure(); Wallpapers.ensureDefault(); Lighting.boot(); GreeterSync.load(); ShellRepo.load(); Cleanup.load(); DiskHealth.load(); CalendarEvents.load(); UsbDevices.start(); SystemSounds.sessionStart(); BluetoothReconnect.start(); }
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
