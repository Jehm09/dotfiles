import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Burbujas de workspaces con el ícono (monocromo) de cada app abierta en ellas.
// Todo el alto de la barra es clicable y al pasar el mouse un resaltado se estira del activo al que
// quedaría. Con un workspace especial abierto aparece un chip con su nombre al lado (clic: esconderlo).
Item {
    id: root
    property var screen
    readonly property int slots: Config.options.bar.workspacesShown
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    // Grupo de N workspaces que contiene al activo (1–5, 6–10…)
    readonly property int base: Math.floor((activeId - 1) / slots) * slots

    implicitWidth: pill.width + (specialChip.shown ? Theme.s(6) + specialChip.implicitWidth : 0)
    implicitHeight: Theme.s(28)
    Behavior on implicitWidth { Anim { duration: 300 } }

    // Workspace especial abierto en este monitor ("" = ninguno). Llega por el evento activespecial
    // ("special:nombre,monitor"); al arrancar, de lo último que informó Hyprland del monitor.
    property string special: (monitor?.lastIpcObject?.specialWorkspace?.name ?? "").replace(/^special:/, "")
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activespecial") return;
            const cut = event.data.lastIndexOf(",");
            if (event.data.slice(cut + 1) === root.screen?.name) root.special = event.data.slice(0, cut).replace(/^special:/, "");
        }
    }

    function bubbleAt(x) {
        for (let i = 0; i < repeater.count; i++) {
            const b = repeater.itemAt(i);
            if (b && x < row.x + b.x + b.width) return i;
        }
        return repeater.count - 1;
    }

    // Burbuja de índice i: [desde, hasta] en x
    function spanOf(i) {
        const b = repeater.itemAt(i);
        return b ? [row.x + b.x, row.x + b.x + b.width] : [Theme.s(3), Theme.s(25)];
    }

    Rectangle {
        id: pill
        width: row.implicitWidth + Theme.s(6)
        height: parent.height
        radius: height / 2
        color: Theme.layer2

        Item {
            id: content
            anchors.fill: parent

            // Indicador del activo: se desliza y se estira
            Rectangle {
                id: indicator
                readonly property Item target: repeater.itemAt(root.activeId - root.base - 1)
                x: target ? row.x + target.x : Theme.s(3)
                width: target ? target.width : Theme.s(22)
                y: Theme.s(3)
                height: Theme.s(22)
                radius: height / 2
                color: Theme.primary
                Behavior on x { Anim { duration: 320 } }
                Behavior on width { Anim { duration: 320 } }
            }

            // Vista previa: del activo al que está bajo el mouse. El borde que va adelante llega antes y el
            // de atrás lo sigue, así se estira en el camino
            Rectangle {
                id: preview
                readonly property int index: mouse.containsMouse ? root.bubbleAt(mouse.mouseX) : root.activeId - root.base - 1
                readonly property var span: (repeater.count, root.spanOf(index))
                property real edgeL: span[0]
                property real edgeR: span[1]
                // Al arrancar cada animación: ¿va hacia la derecha?
                readonly property bool forward: span[0] >= edgeL
                Behavior on edgeL { Anim { duration: preview.forward ? 380 : 200 } }
                Behavior on edgeR { Anim { duration: preview.forward ? 200 : 380 } }
                x: edgeL
                width: edgeR - edgeL
                y: Theme.s(3)
                height: Theme.s(22)
                radius: height / 2
                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, mouse.pressed ? 0.35 : 0.22)
                opacity: mouse.containsMouse ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }

            Row {
                id: row
                x: Theme.s(3)
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    id: repeater
                    model: root.slots
                    delegate: Item {
                        id: bubble
                        required property int index
                        readonly property int wsId: root.base + index + 1
                        readonly property bool isActive: wsId === root.activeId
                        readonly property var main: FocusHistory.order, FocusHistory.mainOn(wsId)
                        readonly property var apps: main ? [main] : []
                        implicitWidth: Math.max(Theme.s(22), icons.implicitWidth + Theme.s(8))
                        implicitHeight: Theme.s(22)

                        // Con Super: el ícono se achica a la esquina de abajo (o se oculta) y aparece el número
                        readonly property bool corner: GlobalState.superHeld && Config.options.bar.superIcons === "corner" && apps.length > 0
                        Row {
                            id: icons
                            transformOrigin: Item.BottomRight
                            scale: bubble.corner ? 0.6 : 1
                            x: bubble.corner ? bubble.width - width - Theme.s(2) : Math.round((bubble.width - width) / 2)
                            y: bubble.corner ? bubble.height - height + Theme.s(1) : Math.round((bubble.height - height) / 2)
                            opacity: GlobalState.superHeld && !bubble.corner ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                            Behavior on scale { Anim { duration: 200 } }
                            Behavior on x { Anim { duration: 200 } }
                            Behavior on y { Anim { duration: 200 } }
                            spacing: Theme.s(3)
                            Repeater {
                                model: bubble.apps
                                delegate: AppIcon {
                                    required property var modelData
                                    anchors.verticalCenter: parent.verticalCenter
                                    readonly property bool mono: Config.options.bar.workspaceIcons === "mono"
                                    size: Theme.s(mono ? 14 : 16)
                                    monochrome: mono
                                    // En color: los workspaces de fondo un poco apagados
                                    opacity: mono || bubble.isActive ? 1 : 0.7
                                    source: AppIcons.forApp(AppIcons.appIdOf(modelData))
                                    fallback: "select_window"
                                    tint: bubble.isActive ? Theme.onPrimary : Theme.textDim
                                }
                            }
                        }
                        // Mientras se mantiene Super: el número de cada workspace
                        Label {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: bubble.corner ? -Theme.s(3) : 0
                            anchors.verticalCenterOffset: bubble.corner ? -Theme.s(2) : 0
                            text: bubble.wsId
                            opacity: GlobalState.superHeld ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                            color: bubble.isActive ? Theme.onPrimary : Theme.textDim
                            font.pixelSize: Theme.s(12)
                            font.weight: Font.DemiBold
                        }
                        Rectangle {
                            visible: bubble.apps.length === 0 && !GlobalState.superHeld
                            anchors.centerIn: parent
                            width: Theme.s(4); height: Theme.s(4); radius: Theme.s(2)
                            color: bubble.isActive ? Theme.onPrimary : Theme.outline
                        }
                    }
                }
            }
        }

        // Clic y rueda en TODO el alto de la barra (no solo la píldora): con el mouse pegado al borde de
        // arriba de la pantalla también funciona
        MouseArea {
            id: mouse
            readonly property real extra: Math.max(0, (Theme.s(Config.options.bar.height) - pill.height) / 2)
            anchors { fill: parent; topMargin: -extra; bottomMargin: -extra }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: Hyprland.dispatch(`hl.dsp.focus({ workspace = ${root.base + root.bubbleAt(mouseX) + 1} })`)
            property real wheelAcc: 0
            onWheel: ev => {
                const step = ev.angleDelta.y !== 0 ? ev.angleDelta.y : -ev.angleDelta.x;
                // Igual que Super+rueda: slot anterior/siguiente del grupo del monitor, circular.
                // Un paso por muesca (120): el touchpad manda muchos deltas chicos.
                wheelAcc += step;
                if (Math.abs(wheelAcc) < 120) return;
                Quickshell.execDetached([Paths.shellctl, "ws", "--action", "focus", "--slot-dir", wheelAcc < 0 ? "+1" : "-1"]);
                wheelAcc = 0;
            }
        }
    }

    // Workspace especial abierto: chip al lado de las burbujas (no las tapa). Se queda con el último
    // nombre mientras se esconde, para que la animación de salida no lo vacíe.
    BarButton {
        id: specialChip
        readonly property bool shown: root.special !== ""
        property string name: ""
        Connections { target: root; function onSpecialChanged() { if (root.special !== "") specialChip.name = root.special; } }
        Component.onCompleted: name = root.special
        x: pill.width + Theme.s(6)
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: Theme.s(24)
        padding: Theme.s(9)
        spacing: Theme.s(5)
        baseColor: Theme.primaryContainer
        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.85
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Behavior on scale { Anim { duration: 300 } }
        tooltip: "Hide " + name
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            text: ({ minimized: "visibility_off", hidden: "visibility_off" })[specialChip.name] ?? "layers"
            fill: true; size: Theme.s(15); color: Theme.onPrimaryContainer
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: specialChip.name; color: Theme.onPrimaryContainer
            font.pixelSize: Theme.s(12); font.weight: Font.Medium
        }
        onClicked: Hyprland.dispatch(`hl.dsp.workspace.toggle_special("${specialChip.name}")`)
    }
}
