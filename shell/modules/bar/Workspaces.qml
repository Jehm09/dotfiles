import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Burbujas de workspaces con el ícono (monocromo) de cada app abierta en ellas.
// Todo el alto de la barra es clicable y al pasar el mouse un resaltado se estira del activo al que
// quedaría. Con un workspace especial abierto aparece un chip con su nombre al lado (clic: esconderlo).
// Al cambiar de workspace, un come-puntos corre del anterior al nuevo y ahí vuelve el indicador (mockup 18, D).
Item {
    id: root
    property var screen
    readonly property int slots: Config.options.bar.workspacesShown
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    // Grupo de N workspaces que contiene al activo (1–5, 6–10…)
    readonly property int base: Math.floor((activeId - 1) / slots) * slots

    implicitWidth: pill.width + (specialChip.shown ? Theme.s(6) + specialChip.implicitWidth : 0)
    // Todo el alto de la barra (la píldora va centrada): el área de clic no puede salirse del ítem, Qt no
    // entrega siempre los eventos fuera de los bordes del padre (tras recargar dejaba de andar arriba)
    implicitHeight: Theme.s(Config.options.bar.height)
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

    // Come-puntos: sale del centro de la burbuja anterior hacia la nueva; mientras corre, el indicador se esconde
    property int lastIndex: activeId - base - 1
    readonly property bool travelling: chompRun.running
    function centerOf(i) { const s = spanOf(i); return (s[0] + s[1]) / 2; }
    onActiveIdChanged: {
        const to = activeId - base - 1;
        const from = chompRun.running ? chomper.cx : centerOf(lastIndex);
        lastIndex = to;
        if (!Config.options.bar.workspaceChomper || Theme.reduceMotion || to < 0) return;
        const dest = centerOf(to);
        if (Math.abs(dest - from) < 1) return;
        chomper.dir = dest > from ? 1 : -1;
        chompRun.from = from;
        chompRun.to = dest;
        chompRun.duration = Math.min(650, 220 + Math.abs(dest - from) / Theme.s(22) * 90);
        chompRun.restart();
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
        height: Theme.s(28)
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        color: Theme.layer2

        Item {
            id: content
            anchors.fill: parent

            // Indicador del activo: se desliza y se estira
            Rectangle {
                id: indicator
                // repeater.count: que se recalcule cuando ya están las burbujas (al recargar el activo llega antes)
                readonly property Item target: (repeater.count, repeater.itemAt(root.activeId - root.base - 1))
                x: target ? row.x + target.x : Theme.s(3)
                width: target ? target.width : Theme.s(22)
                y: Theme.s(3)
                height: Theme.s(22)
                radius: height / 2
                color: Theme.primary
                opacity: root.travelling ? 0 : 1
                Behavior on x { Anim { duration: 320 } }
                Behavior on width { Anim { duration: 320 } }
                Behavior on opacity { NumberAnimation { duration: 140 } }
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
                        // Activo y ya con el indicador (no mientras corre el come-puntos)
                        readonly property bool isActive: wsId === root.activeId && !root.travelling
                        // El come-puntos le pasa por encima: el ícono se apaga un momento
                        readonly property bool covered: root.travelling && Math.abs(row.x + x + width / 2 - chomper.cx) < Theme.s(11)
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
                                    opacity: (mono || bubble.isActive ? 1 : 0.7) * (bubble.covered ? 0.25 : 1)
                                    source: AppIcons.forApp(AppIcons.appIdOf(modelData))
                                    fallback: "select_window"
                                    tint: bubble.isActive ? Theme.textOnPrimary : Theme.textDim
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
                            color: bubble.isActive ? Theme.textOnPrimary : Theme.textDim
                            font.pixelSize: Theme.s(12)
                            font.weight: Font.DemiBold
                        }
                        Rectangle {
                            visible: bubble.apps.length === 0 && !GlobalState.superHeld
                            anchors.centerIn: parent
                            width: Theme.s(4); height: Theme.s(4); radius: Theme.s(2)
                            color: bubble.isActive ? Theme.textOnPrimary : Theme.outline
                        }
                    }
                }
            }

            Item {
                id: chomper
                property real cx: 0
                property real mouth: 40          // apertura de la boca en grados
                property int dir: 1              // 1 = mira a la derecha
                width: Theme.s(16); height: width
                x: cx - width / 2
                anchors.verticalCenter: parent.verticalCenter
                visible: root.travelling
                transform: Scale { origin.x: chomper.width / 2; xScale: chomper.dir }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        id: body
                        readonly property real r: chomper.width / 2
                        readonly property real a: chomper.mouth / 2 * Math.PI / 180
                        strokeColor: "transparent"
                        fillColor: Theme.primary
                        startX: body.r; startY: body.r
                        PathLine { x: body.r + body.r * Math.cos(body.a); y: body.r - body.r * Math.sin(body.a) }
                        PathArc { x: body.r + body.r * Math.cos(body.a); y: body.r + body.r * Math.sin(body.a); radiusX: body.r; radiusY: body.r; useLargeArc: true; direction: PathArc.Counterclockwise }
                        PathLine { x: body.r; y: body.r }
                    }
                }
            }
            NumberAnimation { id: chompRun; target: chomper; property: "cx"; easing.type: Easing.OutCubic }
            // La boca se abre y se cierra mientras corre
            SequentialAnimation {
                running: root.travelling
                loops: Animation.Infinite
                onStopped: chomper.mouth = 40
                NumberAnimation { target: chomper; property: "mouth"; from: 70; to: 6; duration: 100 }
                NumberAnimation { target: chomper; property: "mouth"; from: 6; to: 70; duration: 100 }
            }
        }
    }

    // Clic y rueda en TODO el alto de la barra (no solo la píldora): con el mouse pegado al borde de
    // arriba de la pantalla también funciona
    MouseArea {
        id: mouse
        anchors { left: pill.left; right: pill.right; top: parent.top; bottom: parent.bottom }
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
            fill: true; size: Theme.s(15); color: Theme.textOnPrimaryContainer
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: specialChip.name; color: Theme.textOnPrimaryContainer
            font.pixelSize: Theme.s(12); font.weight: Font.Medium
        }
        onClicked: Hyprland.dispatch(`hl.dsp.workspace.toggle_special("${specialChip.name}")`)
    }
}
