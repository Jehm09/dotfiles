import QtQuick
import Quickshell

// Monitor para un panel que sale "donde está el foco" (búsqueda, sidebar, OSD…). Se fija al abrir y
// no cambia mientras el panel existe: cambiarle `screen` a una ventana viva hace que Quickshell la
// recree y se cae (crash en ProxyWindowBase::completeWindow al cambiar de monitor enfocado).
//
//   FocusedScreen { id: fs; shown: Search.open }
//   LazyLoader { active: fs.alive; PanelWindow { screen: fs.screen … } }
//
// `alive` sigue en true `closeDelay` ms tras cerrar, para la animación de salida. Con `keep`, la ventana sigue
// creada (oculta) mientras el foco no cambie de monitor: abrirla de nuevo no la arma desde cero.
Scope {
    id: root
    property bool shown: false
    property bool keep: false
    property int closeDelay: 450
    property ShellScreen screen: null
    property bool alive: false

    onShownChanged: {
        if (shown) {
            hide.stop();
            if (!alive) screen = Screens.focused;
            alive = true;
        } else hide.restart();
    }
    Timer { id: hide; interval: root.closeDelay; onTriggered: if (!root.shown && !(root.keep && root.screen === Screens.focused)) root.alive = false }
    // Cerrada y el foco pasó a otro monitor: se descarta, la próxima vez se crea en el nuevo
    Connections {
        target: Screens
        enabled: root.keep
        function onFocusedChanged() { if (!root.shown && root.alive && !hide.running && Screens.focused !== root.screen) root.alive = false; }
    }
}
