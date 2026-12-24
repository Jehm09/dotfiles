import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.common.widgets
import qs.services

// Top bar: one per monitor. Each zone's modules and their order come from the config.
// Styles (Settings → Bar → Look):
//   hug      edge-to-edge bar with inverted corners below, as if it joined the windows
//   flat     edge-to-edge bar, straight
//   floating island detached from the edges, all corners rounded
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: bar
        required property var modelData
        screen: modelData
        anchors { top: true; left: true; right: true }

        readonly property var cfg: Config.options.bar
        readonly property string style: cfg.style
        readonly property int barH: Theme.s(cfg.height)
        readonly property int gap: style === "floating" ? Theme.s(6) : 0
        readonly property int cornerR: style === "hug" ? Theme.s(cfg.cornerRadius) : 0

        implicitHeight: barH + gap + cornerR
        // Where the bar ends: tooltips (ToolTipLabel) hang below this
        readonly property int tooltipBelow: gap + barH
        // Auto-hide (Settings → Bar): reserves no space and hides at the top; shows when the mouse reaches
        // the edge, with the sidebar open or while Super is held
        readonly property bool autoHide: cfg.autoHide
        readonly property bool revealed: !autoHide || hover.hovered || GlobalState.sidebarOpen || GlobalState.superHeld || hideLater.running
        exclusiveZone: autoHide ? 0 : barH + gap
        exclusionMode: autoHide ? ExclusionMode.Ignore : ExclusionMode.Normal
        property real slideY: revealed || Theme.reduceMotion ? 0 : -implicitHeight
        Behavior on slideY { Anim { duration: 250 } }
        color: "transparent"
        visible: GlobalState.barVisible
        WlrLayershell.namespace: "shell:bar"
        // Inverted corners take no clicks; when hidden, only a strip at the top edge
        mask: Region { item: bar.revealed ? panel : edge }
        Item { id: edge; width: parent.width; height: Theme.s(3) }
        HoverHandler { id: hover; onHoveredChanged: if (!hovered) hideLater.restart() }
        Timer { id: hideLater; interval: 500 }
        Component.onCompleted: GlobalState.grabWindows = [...GlobalState.grabWindows, bar]
        Component.onDestruction: GlobalState.grabWindows = [...GlobalState.grabWindows].filter(w => w !== bar)

        readonly property color fill: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Theme.panelOpacity - (style === "floating" ? 0.04 : 0))

        readonly property var registry: ({
            start: startC, workspaces: workspacesC, app: appC,
            resources: resourcesC, clock: clockC, media: mediaC,
            tray: trayC, updates: updatesC, status: statusC, notifications: notificationsC
        })

        Component { id: startC; StartButton { screen: bar.screen } }
        Component { id: workspacesC; Workspaces { screen: bar.screen } }
        Component { id: appC; ActiveApp { screen: bar.screen } }
        Component { id: resourcesC; ResourcesModule {} }
        Component { id: clockC; ClockWeather {} }
        Component { id: mediaC; MediaChip {} }
        Component { id: trayC; Tray {} }
        Component { id: updatesC; UpdatesModule {} }
        Component { id: statusC; StatusIcons {} }
        Component { id: notificationsC; NotificationsButton {} }

        component Zone: Row {
            id: zone
            property list<string> modules
            spacing: Theme.s(4)
            Repeater {
                model: zone.modules.filter(m => !bar.cfg.hidden.includes(m))
                delegate: Loader {
                    required property string modelData
                    anchors.verticalCenter: parent?.verticalCenter
                    sourceComponent: bar.registry[modelData] ?? null
                    // A module with nothing to show (`shown: false`) takes no space or spacing
                    visible: item ? (item.shown ?? true) : false
                }
            }
        }

        // Concave corner: the r-sided square minus the circle centered on its opposite corner
        component InvertedCorner: Shape {
            id: corner
            property bool mirrored: false
            width: bar.cornerR; height: bar.cornerR
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { origin.x: corner.width / 2; xScale: corner.mirrored ? -1 : 1 }
            ShapePath {
                strokeWidth: 0
                fillColor: bar.fill
                startX: 0; startY: 0
                PathLine { x: corner.width; y: 0 }
                PathArc { x: 0; y: corner.height; radiusX: corner.width; radiusY: corner.height; direction: PathArc.Counterclockwise }
                PathLine { x: 0; y: 0 }
            }
        }

        Rectangle {
            id: panel
            x: bar.gap
            y: bar.gap
            transform: Translate { y: bar.slideY }
            opacity: bar.revealed || !Theme.reduceMotion ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            width: parent.width - bar.gap * 2
            height: bar.barH
            radius: bar.style === "floating" ? Theme.radiusWindow : 0
            color: bar.fill
            border.width: bar.style === "floating" ? 1 : 0
            border.color: Theme.line
            Rectangle { visible: bar.style === "flat"; anchors.bottom: parent.bottom; width: parent.width; height: Theme.s(1); color: Theme.line }

            Zone { id: leftZone; anchors.left: parent.left; anchors.leftMargin: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; modules: bar.cfg.left }
            // centerAnchor: "group" = the whole group centered; if it's a module name, that module stays
            // pinned at the bar's center and the rest arrange around it
            Zone {
                id: centerZone
                anchors.verticalCenter: parent.verticalCenter
                modules: bar.cfg.center
                readonly property real pivot: {
                    const anchor = Array.from(children).find(c => c.modelData === bar.cfg.centerAnchor && c.visible && c.width > 0);
                    return anchor ? anchor.x + anchor.width / 2 : width / 2;
                }
                x: Math.round(parent.width / 2 - pivot)
            }
            Zone { id: rightZone; anchors.right: parent.right; anchors.rightMargin: Theme.s(8); anchors.verticalCenter: parent.verticalCenter; modules: bar.cfg.right }

            // Sidebar zones (Settings → Bar), side by side: center = its modules; right = from the end of
            // the center to the edge; left = from the edge to the center. If the center grows, the other
            // two shrink. Spans in x: [from, to]
            readonly property real pad: Theme.s(4)
            readonly property var zoneSpans: {
                const cx = centerZone.x - pad, cr = centerZone.x + centerZone.width + pad;
                const spans = { left: [0, cx], center: [cx, cr], right: [cr, width] };
                // The config list isn't a JS array (no flatMap): copy it
                return Array.from(bar.cfg.sidebarZones).map(z => spans[z]).filter(sp => sp && sp[1] - sp[0] > 1);
            }
            function inSidebarZone(x) { return zoneSpans.some(([a, b]) => x >= a && x < b); }

            // A free click opens the sidebar and the wheel changes volume. They go BELOW the modules: buttons
            // keep their click and the workspaces keep their wheel; over icons that don't use the wheel,
            // the event falls through to here.
            Repeater {
                model: panel.zoneSpans
                delegate: MouseArea {
                    required property var modelData
                    z: -1
                    x: modelData[0]; width: modelData[1] - modelData[0]; height: parent.height
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: GlobalState.sidebarOpen = !GlobalState.sidebarOpen
                    // In steps of 2, rounded to even (from 63 %, the first step leaves it at 64 / 62)
                    onWheel: ev => { if (ev.angleDelta.y !== 0) Audio.setVolume(Math.round((Audio.volume + (ev.angleDelta.y > 0 ? 0.02 : -0.02)) * 50) / 50); }
                }
            }
            // The bar is outside the sidebar's focus grab: a click outside its zones closes it as
            // before, and the click goes on to the module below
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                enabled: GlobalState.sidebarOpen
                onPressed: ev => {
                    if (!panel.inSidebarZone(ev.x)) GlobalState.sidebarOpen = false;
                    ev.accepted = false;
                }
            }
            // Zone preview while choosing them in Settings → Bar
            Repeater {
                model: panel.zoneSpans
                delegate: Rectangle {
                    required property var modelData
                    x: modelData[0]; width: modelData[1] - modelData[0]; height: parent.height
                    radius: panel.radius
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                    border.width: 1; border.color: Theme.primary
                    opacity: GlobalState.previewSidebarArea ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }
        }

        InvertedCorner { visible: bar.style === "hug"; x: 0; y: bar.barH; opacity: panel.opacity
            transform: Translate { y: bar.slideY } }
        InvertedCorner { visible: bar.style === "hug"; mirrored: true; x: bar.width - width; y: bar.barH; opacity: panel.opacity
            transform: Translate { y: bar.slideY } }
    }
}
