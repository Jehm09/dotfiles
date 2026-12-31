import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services

// Workspace bubbles with the (monochrome) icon of each app open in them.
// The whole bar height is clickable and on hover a highlight stretches from the active one to the
// target. With a special workspace open a chip with its name shows beside them (click: hide it).
// When switching workspaces, a dot-eater runs from the previous one to the new one and the indicator comes back there.
Item {
    id: root
    property var screen
    readonly property int slots: Config.options.bar.workspacesShown
    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property int activeId: monitor?.activeWorkspace?.id ?? 1
    // Group of N workspaces containing the active one (1–5, 6–10…)
    readonly property int base: Math.floor((activeId - 1) / slots) * slots

    implicitWidth: pill.width + (specialChip.shown ? Theme.s(6) + specialChip.implicitWidth : 0)
    // Full bar height (the pill is centered): the click area can't leave the item, Qt doesn't always
    // deliver events outside the parent's bounds (after a reload it stopped working at the top)
    implicitHeight: Theme.s(Config.options.bar.height)
    Behavior on implicitWidth { Anim { duration: Theme.ms(300) } }

    // Special workspace open on this monitor ("" = none). Comes from the activespecial event
    // ("special:name,monitor"); at startup, from what Hyprland last reported for the monitor.
    property string special: (monitor?.lastIpcObject?.specialWorkspace?.name ?? "").replace(/^special:/, "")
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activespecial") return;
            const cut = event.data.lastIndexOf(",");
            if (event.data.slice(cut + 1) === root.screen?.name) root.special = event.data.slice(0, cut).replace(/^special:/, "");
        }
    }

    // Dot-eater: leaves from the center of the previous bubble toward the new one; while it runs, the indicator hides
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

    // Bubble at index i: [from, to] in x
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

            // Active indicator: slides and stretches
            Rectangle {
                id: indicator
                // repeater.count: recompute once the bubbles exist (on reload the active one arrives first)
                readonly property Item target: (repeater.count, repeater.itemAt(root.activeId - root.base - 1))
                x: target ? row.x + target.x : Theme.s(3)
                width: target ? target.width : Theme.s(22)
                y: Theme.s(3)
                height: Theme.s(22)
                radius: height / 2
                color: Theme.primary
                opacity: root.travelling ? 0 : 1
                Behavior on x { Anim { duration: Theme.ms(320) } }
                Behavior on width { Anim { duration: Theme.ms(320) } }
                Behavior on opacity { NumberAnimation { duration: Theme.ms(140) } }
            }

            // Preview: from the active one to the one under the mouse. The leading edge arrives first and the
            // trailing one follows, so it stretches on the way
            Rectangle {
                id: preview
                readonly property int index: mouse.containsMouse ? root.bubbleAt(mouse.mouseX) : root.activeId - root.base - 1
                readonly property var span: (repeater.count, root.spanOf(index))
                property real edgeL: span[0]
                property real edgeR: span[1]
                // When each animation starts: is it going right?
                readonly property bool forward: span[0] >= edgeL
                Behavior on edgeL { Anim { duration: Theme.ms(preview.forward ? 380 : 200) } }
                Behavior on edgeR { Anim { duration: Theme.ms(preview.forward ? 200 : 380) } }
                x: edgeL
                width: edgeR - edgeL
                y: Theme.s(3)
                height: Theme.s(22)
                radius: height / 2
                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, mouse.pressed ? 0.35 : 0.22)
                opacity: mouse.containsMouse ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } }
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
                        // Active and already with the indicator (not while the dot-eater runs)
                        readonly property bool isActive: wsId === root.activeId && !root.travelling
                        // The dot-eater passes over it: the icon dims for a moment
                        readonly property bool covered: root.travelling && Math.abs(row.x + x + width / 2 - chomper.cx) < Theme.s(11)
                        readonly property var main: FocusHistory.order, FocusHistory.mainOn(wsId)
                        readonly property var apps: main ? [main] : []
                        implicitWidth: Math.max(Theme.s(22), icons.implicitWidth + Theme.s(8))
                        implicitHeight: Theme.s(22)

                        // With Super: the icon shrinks to the bottom corner (or hides) and the number shows
                        readonly property bool corner: GlobalState.superHeld && Config.options.bar.superIcons === "corner" && apps.length > 0
                        Row {
                            id: icons
                            transformOrigin: Item.BottomRight
                            scale: bubble.corner ? 0.6 : 1
                            x: bubble.corner ? bubble.width - width - Theme.s(2) : Math.round((bubble.width - width) / 2)
                            y: bubble.corner ? bubble.height - height + Theme.s(1) : Math.round((bubble.height - height) / 2)
                            opacity: GlobalState.superHeld && !bubble.corner ? 0 : 1
                            Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
                            Behavior on scale { Anim { duration: Theme.ms(200) } }
                            Behavior on x { Anim { duration: Theme.ms(200) } }
                            Behavior on y { Anim { duration: Theme.ms(200) } }
                            spacing: Theme.s(3)
                            Repeater {
                                model: bubble.apps
                                delegate: AppIcon {
                                    required property var modelData
                                    anchors.verticalCenter: parent.verticalCenter
                                    readonly property bool mono: Config.options.bar.workspaceIcons === "mono"
                                    size: Theme.s(mono ? 14 : 16)
                                    monochrome: mono
                                    // In color: background workspaces a bit dimmed
                                    opacity: (mono || bubble.isActive ? 1 : 0.7) * (bubble.covered ? 0.25 : 1)
                                    source: AppIcons.forApp(AppIcons.appIdOf(modelData))
                                    fallback: "select_window"
                                    tint: bubble.isActive ? Theme.textOnPrimary : Theme.textDim
                                }
                            }
                        }
                        // While Super is held: each workspace's number
                        Label {
                            anchors.centerIn: parent
                            anchors.horizontalCenterOffset: bubble.corner ? -Theme.s(3) : 0
                            anchors.verticalCenterOffset: bubble.corner ? -Theme.s(2) : 0
                            text: bubble.wsId
                            opacity: GlobalState.superHeld ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.ms(120) } }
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
                property real mouth: 40          // mouth opening in degrees
                property int dir: 1              // 1 = facing right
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
            // The mouth opens and closes while it runs
            SequentialAnimation {
                running: root.travelling
                loops: Animation.Infinite
                onStopped: chomper.mouth = 40
                NumberAnimation { target: chomper; property: "mouth"; from: 70; to: 6; duration: 100 }
                NumberAnimation { target: chomper; property: "mouth"; from: 6; to: 70; duration: 100 }
            }
        }
    }

    // Click and wheel on the WHOLE bar height (not just the pill): works with the mouse pressed against the top
    // edge of the screen too
    MouseArea {
        id: mouse
        anchors { left: pill.left; right: pill.right; top: parent.top; bottom: parent.bottom }
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: Hyprland.dispatch(`hl.dsp.focus({ workspace = ${root.base + root.bubbleAt(mouseX) + 1} })`)
        property real wheelAcc: 0
        onWheel: ev => {
            const step = ev.angleDelta.y !== 0 ? ev.angleDelta.y : -ev.angleDelta.x;
            // Same as Super+wheel: previous/next slot of the monitor's group, wrapping.
            // One step per notch (120): touchpads send many small deltas.
            wheelAcc += step;
            if (Math.abs(wheelAcc) < 120) return;
            Quickshell.execDetached([Paths.shellctl, "ws", "--action", "focus", "--slot-dir", wheelAcc < 0 ? "+1" : "-1"]);
            wheelAcc = 0;
        }
    }

    // Special workspace open: chip beside the bubbles (doesn't cover them). Keeps the last
    // name while hiding, so the exit animation doesn't empty it.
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
        Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
        Behavior on scale { Anim { duration: Theme.ms(300) } }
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
