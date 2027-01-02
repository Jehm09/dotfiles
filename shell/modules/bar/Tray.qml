import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.common
import qs.common.widgets
import qs.services

// System tray and minimized windows (click to restore them).
Row {
    id: root
    spacing: Theme.s(2)
    height: Theme.s(28)

    // The icon's .desktop, by id or title. Electron adds "_status_icon_N" to the id, and an empty title would match any
    // entry without StartupWMClass (Glassy Music showed up as the polkit agent)
    function entryOf(item) {
        for (const key of [String(item.id ?? "").replace(/_status_icon_\d+$/, ""), item.title]) {
            const entry = key ? DesktopEntries.heuristicLookup(key) : null;
            if (entry) return entry;
        }
        return null;
    }
    // Windows of a tray icon's app: by the icon's id/title and by its .desktop
    function norm(t) { return String(t ?? "").toLowerCase().replace(/[^a-z0-9]/g, ""); }
    function windowsOf(item) {
        const keys = [norm(item.id), norm(item.title)].filter(k => k.length >= 3);
        const entry = entryOf(item);
        if (entry) keys.push(norm(entry.id), norm(entry.startupClass), norm(entry.name));
        return Hyprland.toplevels.values.filter(t => {
            const id = AppIcons.appIdOf(t), cls = norm(id);
            // Steam games (steam_app_<id>) are game windows, not Steam's: without this the prefix mixes them
            if (/^steam_app_\d+$/.test(id)) return false;
            return cls.length >= 3 && keys.some(k => k && (k === cls || k.startsWith(cls) || cls.startsWith(k)));
        });
    }
    // Left click: the window always shows up where you are. If it exists on another workspace or monitor
    // it's brought to the current one and focused; if there's none (closed to tray), the app opens it.
    // Without a window: Steam ignores Activate (it's relaunched and shows its window); menu-only ones are
    // relaunched through their .desktop if they have one, otherwise they show the menu
    function launch(item, menu) {
        const identity = `${item.id ?? ""} ${item.title ?? ""} ${item.tooltipTitle ?? ""}`.toLowerCase();
        const entry = entryOf(item);
        if (identity.includes("steam")) Quickshell.execDetached(["sh", "-c", "steam || flatpak run com.valvesoftware.Steam"]);
        else if (item.onlyMenu && entry) entry.execute();
        else if (item.onlyMenu) menu?.open();
        else item.activate();
    }
    function bringHere(item, menu) {
        const wins = windowsOf(item);
        const ws = Hyprland.focusedMonitor?.activeWorkspace?.id;
        if (wins.length === 0 || ws === undefined) { launch(item, menu); return; }
        for (const t of wins) {
            const addr = t.address.startsWith("0x") ? t.address : "0x" + t.address;
            if (t.workspace?.id !== ws) Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${ws}, follow = false, window = "address:${addr}" })`);
        }
        const last = wins[wins.length - 1];
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${last.address.startsWith("0x") ? last.address : "0x" + last.address}" })`);
    }

    // Once per app: Discord registers the same icon twice (with its fixed name and its unique D-Bus one)
    Repeater {
        model: SystemTray.items.values.filter((it, i, all) => all.findIndex(o => o.id === it.id && o.title === it.title) === i)
        delegate: BarButton {
            id: item
            required property var modelData
            implicitWidth: Theme.s(24)
            implicitHeight: Theme.s(24)
            anchors.verticalCenter: parent.verticalCenter
            radius: Theme.radiusSmall
            // App name on hover: its .desktop one; without it, the one the icon gives
            tooltip: root.entryOf(item.modelData)?.name
                || item.modelData.tooltipTitle || item.modelData.title || item.modelData.id
            // An icon sent by name (Steam) is the theme's if it has it; otherwise, the app's own
            readonly property string iconName: /^image:\/\/icon\/([^?]+)/.exec(modelData.icon)?.[1] ?? ""
            AppIcon { size: Theme.s(17); source: AppIcons.files[item.iconName] ? AppIcons.path(item.iconName) : item.modelData.icon; fallback: "apps" }
            onClicked: m => {
                if (m.button === Qt.RightButton) menu.open();
                else if (m.button === Qt.MiddleButton) item.modelData.secondaryActivate();
                else root.bringHere(item.modelData, menu);
            }
            QsMenuAnchor {
                id: menu
                menu: item.modelData.menu
                anchor.item: item
                anchor.rect.y: item.height + Theme.s(6)
            }
        }
    }

    Repeater {
        model: Minimized.windows
        delegate: BarButton {
            required property var modelData
            implicitWidth: Theme.s(24)
            implicitHeight: Theme.s(24)
            anchors.verticalCenter: parent.verticalCenter
            radius: Theme.radiusSmall
            baseColor: Theme.layer2
            tooltip: AppIcons.nameFor(AppIcons.appIdOf(modelData)) || modelData.title
            AppIcon { size: Theme.s(15); source: AppIcons.forApp(AppIcons.appIdOf(modelData)); fallback: "select_window" }
            onClicked: Minimized.restore(modelData)
        }
    }
}
