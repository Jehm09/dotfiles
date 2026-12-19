import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Botón de inicio (ícono configurable). Clic: menú de la ventana activa.
BarButton {
    id: root
    implicitWidth: Theme.s(32)
    active: menu.open

    property var screen
    // Ventana sobre la que actúa el menú: la activa al abrirlo, solo si está en el workspace visible de
    // este monitor (en un escritorio vacío Hyprland sigue reportando la última ventana enfocada)
    property var target: null
    function currentWindow() {
        const w = Hyprland.activeToplevel;
        const ws = Hyprland.monitorFor(screen)?.activeWorkspace?.id;
        return w && w.workspace?.id === ws ? w : null;
    }
    readonly property string iconKind: Config.options.bar.startIcon

    function act(dispatch) {
        menu.open = false;
        if (!target) return;
        const addr = target.address.startsWith("0x") ? target.address : "0x" + target.address;
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addr}" })`);
        Hyprland.dispatch(dispatch);
    }

    Text {
        visible: root.iconKind === "arch"
        text: ""
        font.family: Theme.fontMono
        font.pixelSize: Theme.s(17)
        color: Theme.primary
        scale: menu.open ? 0.88 : 1
        Behavior on scale { Anim {} }
    }
    // Imagen propia: startIcon guarda la ruta
    readonly property bool customIcon: iconKind.startsWith("/")
    Image {
        visible: root.customIcon
        source: root.customIcon ? "file://" + root.iconKind : ""
        width: Theme.s(18); height: Theme.s(18)
        sourceSize: Qt.size(Theme.s(36), Theme.s(36))
        fillMode: Image.PreserveAspectFit
        smooth: true; mipmap: true
    }
    Icon {
        visible: root.iconKind !== "arch" && !root.customIcon
        text: ({ spark: "auto_awesome", dot: "circle", grid: "apps" })[root.iconKind] ?? "auto_awesome"
        fill: true
        color: Theme.primary
    }

    // Qué hace cada clic (Settings → Bar → Start button). La vista general todavía no existe: abre la búsqueda.
    function run(action) {
        if (action === "menu") { target = currentWindow(); menu.open = !menu.open; }
        else if (action === "launcher" || action === "overview") Search.toggle("");
        else if (action === "sidebar") GlobalState.sidebarOpen = !GlobalState.sidebarOpen;
    }
    onClicked: m => run(m.button === Qt.RightButton ? Config.options.bar.startRight : Config.options.bar.startLeft)

    BarPopup {
        id: menu
        anchorItem: root
        lazyContent: Component {
            Column {
                spacing: Theme.s(2)
                Item {
                    width: Theme.s(240)
                    height: Theme.s(34)
                    AppIcon {
                        id: headIcon
                        x: Theme.s(10)
                        anchors.verticalCenter: parent.verticalCenter
                        source: root.target ? AppIcons.forApp(AppIcons.appIdOf(root.target)) : ""
                        fallback: root.target ? "select_window" : "desktop_windows"
                        tint: Theme.primary
                    }
                    Label {
                        anchors.left: headIcon.right
                        anchors.leftMargin: Theme.s(8)
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.s(10)
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.target ? (AppIcons.nameFor(AppIcons.appIdOf(root.target)) || root.target.title || "Window") : "Desktop · no window"
                        color: Theme.textHi
                        font.weight: Font.Medium
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Theme.s(1); color: Theme.line }
                }
                MenuItem { icon: "open_in_full"; text: "Maximize"; shortcut: "Super D"; enabled: !!root.target
                    onTriggered: root.act(`hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })`) }
                MenuItem { icon: "minimize"; text: "Minimize"; shortcut: "Super H"; enabled: !!root.target
                    onTriggered: { menu.open = false; Minimized.minimize(root.target); } }
                MenuItem { icon: "close"; text: "Close"; shortcut: "Super Q"; danger: true; enabled: !!root.target
                    onTriggered: root.act(`hl.dsp.window.close()`) }
            }
        }
    }
}
