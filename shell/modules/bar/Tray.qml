import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.common
import qs.common.widgets
import qs.services

// Bandeja del sistema y ventanas minimizadas (clic para restaurarlas).
Row {
    id: root
    spacing: Theme.s(2)
    height: Theme.s(28)

    // Ventanas de la app de un ícono de la bandeja: por id/título del ícono y por su .desktop
    function norm(t) { return String(t ?? "").toLowerCase().replace(/[^a-z0-9]/g, ""); }
    function windowsOf(item) {
        const keys = [norm(item.id), norm(item.title)].filter(k => k.length >= 3);
        const entry = DesktopEntries.heuristicLookup(item.id) ?? DesktopEntries.heuristicLookup(item.title);
        if (entry) keys.push(norm(entry.id), norm(entry.startupClass), norm(entry.name));
        return Hyprland.toplevels.values.filter(t => {
            const id = AppIcons.appIdOf(t), cls = norm(id);
            // Los juegos de Steam (steam_app_<id>) son ventanas del juego, no de Steam: sin esto el prefijo los mezcla
            if (/^steam_app_\d+$/.test(id)) return false;
            return cls.length >= 3 && keys.some(k => k && (k === cls || k.startsWith(cls) || cls.startsWith(k)));
        });
    }
    // Clic izquierdo: la ventana siempre aparece donde estás. Si ya existe en otro workspace o monitor
    // se trae al actual y se enfoca; si no hay ninguna (cerrada a la bandeja), la app la abre.
    // Sin ventana: Steam ignora Activate (se relanza y muestra su ventana); los que solo traen menú se
    // relanzan por su .desktop si lo tienen, si no muestran el menú
    function launch(item, menu) {
        const identity = `${item.id ?? ""} ${item.title ?? ""} ${item.tooltipTitle ?? ""}`.toLowerCase();
        const entry = DesktopEntries.heuristicLookup(item.id) ?? DesktopEntries.heuristicLookup(item.title);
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

    // Una vez por app: Discord registra el mismo ícono dos veces (con su nombre fijo y con el único de D-Bus)
    Repeater {
        model: SystemTray.items.values.filter((it, i, all) => all.findIndex(o => o.id === it.id && o.title === it.title) === i)
        delegate: BarButton {
            id: item
            required property var modelData
            implicitWidth: Theme.s(24)
            implicitHeight: Theme.s(24)
            anchors.verticalCenter: parent.verticalCenter
            radius: Theme.radiusSmall
            // Nombre de la app al pasar el mouse: el de su .desktop; si no tiene, el que da el ícono
            tooltip: (DesktopEntries.heuristicLookup(item.modelData.id) ?? DesktopEntries.heuristicLookup(item.modelData.title))?.name
                || item.modelData.tooltipTitle || item.modelData.title || item.modelData.id
            AppIcon { size: Theme.s(17); source: item.modelData.icon; fallback: "apps" }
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
