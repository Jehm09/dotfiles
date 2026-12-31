pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// UI state shared between modules, and the global shortcuts that change it
// (same names as before, so the keybinds don't change).
Singleton {
    id: root
    // Panel open below the bar: "" | controls | calendar | weather | music | wifi | bluetooth | output | input | session
    property string panel: ""
    property real panelX: -1                // center of the bar item that opened it; -1 = its usual place
    property Item panelItem: null           // bar item with a panel under the mouse: pressing it swaps, without closing first
    property string panelAtPress: ""        // the one a press on the bar just closed: the click that follows doesn't reopen it
    // `item`: the bar item clicked; `usual`: its usual place, not below the item (free spot of the bar)
    function togglePanel(name, item, usual) {
        const again = panel === name || (!!item && panelAtPress === name);
        panelAtPress = "";
        if (!again) panelX = item && !usual ? item.mapToItem(null, item.width / 2, 0).x : -1;
        panel = again ? "" : name;
    }
    function show(name) { panelX = -1; panel = name; }
    property bool doNotDisturb: false
    property bool barVisible: true
    // Windows usable with a panel open without closing it (they join its focus grab): the bar,
    // so the wheel (volume) keeps working, and notification popups, to close them or use their buttons
    property list<QtObject> grabWindows: []
    property bool superHeld: false          // numbers on the bubbles while Super is held
    // Settings → Bar highlights the click/wheel zone on the bar while it's being adjusted
    property bool previewSidebarArea: false
    // When Settings closes: the zone preview turns off and it goes back home (reopening with
    // Super+I shouldn't land on the last page someone asked for, e.g. System monitor from the bar)
    onSettingsOpenChanged: if (!settingsOpen) { previewSidebarArea = false; settingsPage = ""; }
    property bool mediaOpen: false          // Super+M
    property bool wallpaperSelectorOpen: false   // Super+Ctrl+T
    property string wallpaperTarget: ""     // Settings → Background: monitor it applies to ("" = all)
    property bool settingsOpen: false
    property bool lockPreview: false        // sample lock screen, without locking
    property string settingsPage: ""
    signal settingsRaise()
    // Lock now (modules/lock/Lock.qml), without going through loginctl → hypridle: if hypridle is paused
    // (fullscreen, Keep awake) that round trip never arrives and the Lock button did nothing
    signal lockRequested()
    function openSettings(page) { settingsPage = page ?? ""; settingsOpen = true; settingsRaise(); }
    // Go to another page from inside Settings (sub-pages: "sound/sounds", "notifications/app/<app>")
    signal settingsNavigate(string page)
    // Popup open inside Settings (Esc closes it first)
    property var settingsModal: null
    // Calendar window, on a day ("YYYY-MM-DD"; empty = today) and a section (day | upcoming | weather)
    property bool calendarOpen: false
    property string calendarDay: ""
    property string calendarPanel: "day"
    signal calendarRaise()
    function openCalendar(day, panel) { calendarDay = day ?? ""; calendarPanel = panel || "day"; calendarOpen = true; calendarRaise(); }

    // From a terminal: qs -p <shell> ipc call sidebar toggle
    IpcHandler {
        target: "sidebar"
        function toggle(): void { root.togglePanel("controls", null); }
        function open(): void { root.show("controls"); }
        function panel(name: string): void { root.show(name); }
        function close(): void { root.panel = ""; }
    }

    GlobalShortcut { name: "sidebarRightToggle"; description: "Toggle the controls"; onPressed: root.togglePanel("controls", null) }
    GlobalShortcut { name: "bluetoothToggle"; description: "Toggle the Bluetooth devices"; onPressed: root.togglePanel("bluetooth", null) }
    GlobalShortcut { name: "sessionToggle"; description: "Toggle session menu"; onPressed: root.togglePanel("session", null) }
    GlobalShortcut { name: "sidebarRightOpen"; onPressed: root.show("controls") }
    GlobalShortcut { name: "sidebarRightClose"; onPressed: root.panel = "" }
}
