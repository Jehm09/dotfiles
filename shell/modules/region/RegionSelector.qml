pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Selector de región (Super+Shift+S / X / A / R): la pantalla congelada y oscurecida, las ventanas
// resaltadas al pasar el mouse (gana la más chica bajo el cursor), arrastrar para una región libre y
// una barra abajo para cambiar de acción. Esc o clic derecho cancelan.
Scope {
    LazyLoader {
        active: RegionTools.active

        Variants {
            model: Quickshell.screens

            PanelWindow {
                id: win
                required property ShellScreen modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "shell:region"
                WlrLayershell.keyboardFocus: modelData.name === Screens.focused?.name ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                color: "black"

                readonly property var mon: Hyprland.monitorFor(modelData)?.lastIpcObject ?? ({})
                readonly property int wsId: Hyprland.monitorFor(modelData)?.activeWorkspace?.id ?? -1
                // Ventanas visibles de este monitor, en coordenadas del monitor
                readonly property var boxes: Hyprland.toplevels.values
                    .filter(t => t.lastIpcObject?.at && (t.workspace?.id === wsId || t.lastIpcObject.pinned) && !t.lastIpcObject.hidden)
                    .map(t => ({
                        x: t.lastIpcObject.at[0] - (mon.x ?? 0), y: t.lastIpcObject.at[1] - (mon.y ?? 0),
                        w: t.lastIpcObject.size[0], h: t.lastIpcObject.size[1],
                        appId: AppIcons.appIdOf(t), title: t.title ?? ""
                    }))
                    .filter(b => b.x < win.width && b.y < win.height && b.x + b.w > 0 && b.y + b.h > 0)

                property real mx: -1
                property real my: -1
                property bool dragging: false
                // Ya elegida: la selección queda quieta hasta que se cierra (sin volver a la ventana sugerida)
                property bool done: false
                property real sx: 0
                property real sy: 0
                // La más chica bajo el cursor (una ventana flotante encima gana a la de atrás)
                readonly property var hovered: dragging || mx < 0 ? null
                    : boxes.filter(b => mx >= b.x && mx < b.x + b.w && my >= b.y && my < b.y + b.h)
                        .sort((a, b) => a.w * a.h - b.w * b.h)[0] ?? null
                readonly property var sel: dragging
                    ? { x: Math.min(sx, mx), y: Math.min(sy, my), w: Math.abs(mx - sx), h: Math.abs(my - sy) }
                    : hovered

                // Entrada suave del velo
                property real appear: 0
                Component.onCompleted: appear = 1
                Behavior on appear { NumberAnimation { duration: 160 } }

                Image {
                    anchors.fill: parent
                    source: "file://" + RegionTools.frozen(win.modelData.name)
                    cache: false
                    asynchronous: false
                    smooth: true
                }

                // Velo alrededor de la selección (4 bandas) o en toda la pantalla
                readonly property color veil: Qt.rgba(0, 0, 0, 0.45 * appear)
                Rectangle { color: win.veil; x: 0; y: 0; width: parent.width; height: win.sel ? win.sel.y : parent.height }
                Rectangle { visible: !!win.sel; color: win.veil; x: 0; y: win.sel ? win.sel.y + win.sel.h : 0; width: parent.width; height: win.sel ? parent.height - y : 0 }
                Rectangle { visible: !!win.sel; color: win.veil; x: 0; y: win.sel?.y ?? 0; width: win.sel?.x ?? 0; height: win.sel?.h ?? 0 }
                Rectangle { visible: !!win.sel; color: win.veil; x: win.sel ? win.sel.x + win.sel.w : 0; y: win.sel?.y ?? 0; width: win.sel ? parent.width - x : 0; height: win.sel?.h ?? 0 }

                // Guías del cursor
                Rectangle { visible: win.mx >= 0 && !win.hovered; x: win.mx; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.35) }
                Rectangle { visible: win.mx >= 0 && !win.hovered; y: win.my; height: 1; width: parent.width; color: Qt.rgba(1, 1, 1, 0.35) }

                // Marco de la selección
                Rectangle {
                    id: frame
                    visible: !!win.sel
                    x: win.sel?.x ?? 0; y: win.sel?.y ?? 0
                    width: win.sel?.w ?? 0; height: win.sel?.h ?? 0
                    color: win.dragging ? "transparent" : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.08)
                    border.width: Theme.s(2)
                    border.color: Theme.primary
                    radius: win.dragging ? 0 : Theme.radiusSmall
                    Behavior on x { enabled: !win.dragging; Anim { duration: 160 } }
                    Behavior on y { enabled: !win.dragging; Anim { duration: 160 } }
                    Behavior on width { enabled: !win.dragging; Anim { duration: 160 } }
                    Behavior on height { enabled: !win.dragging; Anim { duration: 160 } }

                    // Esquinas
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            visible: win.dragging
                            width: Theme.s(10); height: width; radius: Theme.s(2)
                            color: Theme.primary
                            x: (index % 2 ? frame.width : 0) - width / 2
                            y: (index > 1 ? frame.height : 0) - height / 2
                        }
                    }

                    // Etiqueta: app de la ventana, o el tamaño al arrastrar
                    Rectangle {
                        readonly property bool below: frame.y < Theme.s(40)
                        x: Math.min(Math.max(0, -frame.x), frame.width - width)
                        y: below ? Theme.s(8) : -height - Theme.s(8)
                        width: tagRow.implicitWidth + Theme.s(16); height: Theme.s(28)
                        radius: Theme.radiusControl
                        color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.95)
                        border.width: 1; border.color: Theme.line
                        Row {
                            id: tagRow
                            anchors.centerIn: parent
                            spacing: Theme.s(6)
                            AppIcon {
                                visible: !win.dragging && !!win.hovered
                                size: Theme.s(16)
                                source: win.hovered ? AppIcons.forApp(win.hovered.appId) : ""
                                fallback: "select_window"
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Label {
                                text: win.dragging || !win.hovered
                                    ? `${Math.round(win.sel?.w ?? 0)} × ${Math.round(win.sel?.h ?? 0)}`
                                    : (AppIcons.nameFor(win.hovered.appId) || win.hovered.title || "Window")
                                color: Theme.textHi
                                font.pixelSize: Theme.s(12)
                                font.features: ({ "tnum": 1 })
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, Theme.s(260))
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.CrossCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    focus: true
                    Keys.onEscapePressed: RegionTools.cancel()
                    Keys.onPressed: e => {
                        const k = { "1": "copy", "2": "ocr", "3": "search", "4": "record", "5": "explain" }[e.text];
                        if (k && RegionTools.action !== "share") RegionTools.action = k;
                    }
                    onPositionChanged: m => { if (win.done) return; win.mx = m.x; win.my = m.y; if (pressed && !win.dragging && Math.hypot(m.x - win.sx, m.y - win.sy) > Theme.s(4)) win.dragging = true; }
                    onPressed: m => {
                        if (m.button === Qt.RightButton) { RegionTools.cancel(); return; }
                        win.sx = m.x; win.sy = m.y; win.mx = m.x; win.my = m.y;
                    }
                    onReleased: m => {
                        if (m.button !== Qt.LeftButton) return;
                        const r = win.dragging ? win.sel
                            : win.hovered ?? { x: 0, y: 0, w: win.width, h: win.height };   // clic en el escritorio: monitor entero
                        win.done = true;
                        // Recortar a los bordes del monitor
                        const x = Math.max(0, r.x), y = Math.max(0, r.y);
                        RegionTools.finish(win.modelData, x, y, Math.min(r.x + r.w, win.width) - x, Math.min(r.y + r.h, win.height) - y);
                    }
                    onExited: if (!pressed && !win.done) { win.mx = -1; win.my = -1; }
                }

                // Barra de acciones (solo en el monitor enfocado; eligiendo qué compartir no hay acciones)
                Rectangle {
                    visible: win.modelData.name === Screens.focused?.name && RegionTools.action !== "share"
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.s(36) - (1 - win.appear) * Theme.s(20) }
                    opacity: win.dragging ? 0.25 : win.appear
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    width: toolbar.implicitWidth + Theme.s(12); height: Theme.s(48)
                    radius: Theme.radiusCard
                    color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.95)
                    border.width: 1; border.color: Theme.line
                    Row {
                        id: toolbar
                        anchors.centerIn: parent
                        spacing: Theme.s(4)
                        Repeater {
                            model: [
                                { k: "copy", icon: "screenshot_region", label: "Screenshot" },
                                { k: "ocr", icon: "document_scanner", label: "Text" },
                                { k: "search", icon: "image_search", label: "Lens" },
                                { k: "record", icon: "videocam", label: "Record" },
                                { k: "explain", icon: "translate", label: "Explain" }
                            ]
                            delegate: BarButton {
                                required property var modelData
                                required property int index
                                readonly property bool on: RegionTools.action === modelData.k
                                implicitHeight: Theme.s(36)
                                padding: Theme.s(12)
                                baseColor: on ? Theme.primary : "transparent"
                                Icon { text: modelData.icon; fill: parent.parent.on; size: Theme.s(18); color: parent.parent.on ? Theme.textOnPrimary : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                Label { text: modelData.label; color: parent.parent.on ? Theme.textOnPrimary : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                Label { text: index + 1; font.family: Theme.fontMono; font.pixelSize: Theme.s(10); color: parent.parent.on ? Theme.textOnPrimary : Theme.textDim; opacity: 0.7; anchors.verticalCenter: parent.verticalCenter }
                                onClicked: RegionTools.action = modelData.k
                            }
                        }
                        Rectangle { width: 1; height: Theme.s(24); color: Theme.line; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "Drag, or click a window · Esc"; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter; rightPadding: Theme.s(8); leftPadding: Theme.s(4) }
                    }
                }
            }
        }
    }
}
