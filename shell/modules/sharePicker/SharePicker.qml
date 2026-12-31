pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Screen share picker (Discord, Meet, OBS…), instead of hyprland-share-picker. xdph runs
// `shellctl share-picker` (hypr/xdph.conf), which leaves what can be shared in a JSON and calls open();
// the choice goes back to shellctl through the `response` file ("r/screen:DP-1"…; empty = cancel).
Scope {
    id: root
    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/shell-share"
    property var request: null
    property bool drawing: false          // drawing the region: the window hides meanwhile
    readonly property bool open: request !== null && !drawing
    property string tab: "screens"
    property bool remember: false
    property string screenSel: ""
    property string windowSel: ""
    property string workspaceSel: ""
    property var region: null             // { output, x, y, w, h } logical, relative to the monitor

    readonly property var outputs: [...(request?.outputs ?? [])].sort((a, b) => a.x - b.x || a.y - b.y)
    // Regular workspaces in order (1, 2, 3…); special ones (minimized, hidden…) aren't offered
    readonly property var workspaces: (request?.workspaces ?? [])
        .map(w => Object.assign({ num: Hyprland.workspaces.values.find(h => h.name === w.name)?.id ?? (/^\d+$/.test(w.name) ? Number(w.name) : -1) }, w))
        .filter(w => w.num > 0 && !w.name.startsWith("special:"))
        .sort((a, b) => a.num - b.num)
    readonly property var selection: ({
        screens: screenSel && "screen:" + screenSel,
        windows: windowSel && "window:" + windowSel,
        workspaces: workspaceSel && "workspace-id:" + workspaceSel,
        region: region ? `region:${region.output}@${region.x},${region.y},${region.w},${region.h}` : ""
    })[tab]

    function show(req) {
        tab = "screens";
        remember = !!req.allowToken;
        const outs = req.outputs ?? [];
        screenSel = (outs.find(o => o.name === Screens.focused?.name) ?? outs[0])?.name ?? "";
        windowSel = ""; workspaceSel = ""; region = null; drawing = false;
        request = req;
    }
    function respond(text) {
        request = null;
        drawing = false;
        Quickshell.execDetached(["sh", "-c", "printf %s \"$1\" > \"$2.tmp\" && mv \"$2.tmp\" \"$2\"", "_", text, dir + "/response"]);
    }
    function share() { if (selection) respond((remember ? "r" : "") + "/" + selection); }
    function cancel() { respond(""); }
    function drawRegion() { drawing = true; RegionTools.startAfterClose("share"); }

    // Reloaded mid-choice: shellctl keeps waiting for an answer that won't come anymore
    Component.onCompleted: Quickshell.execDetached(["sh", "-c", "[ -e \"$1/request.json\" ] && printf '' > \"$1/response\"", "_", dir])

    FileView {
        id: reqFile
        onLoaded: {
            try { root.show(JSON.parse(text())); } catch (e) { root.cancel(); }
        }
        onLoadFailed: root.cancel()
    }
    IpcHandler {
        target: "sharePicker"
        function open(path: string): string {
            if (reqFile.path === path) reqFile.reload();
            else reqFile.path = path;
            return "ok";
        }
    }
    Connections {
        target: RegionTools
        function onSharePicked(output, x, y, w, h) { if (root.drawing) root.region = { output, x, y, w, h }; }
        function onActiveChanged() { if (!RegionTools.active) root.drawing = false; }
    }

    // Hyprland windows for the previews: xdph gives the address in hex without 0x
    function toplevel(address) {
        return address ? Hyprland.toplevels.values.find(t => t.address.replace(/^0x/, "") === address) ?? null : null;
    }
    function monitorInfo(name) { return Screens.ordered.find(m => m.name === name) ?? null; }
    function appName(cls) { return AppIcons.nameFor(cls) || cls; }

    FocusedScreen { id: fs; shown: root.open }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            property bool ready: false
            readonly property bool shown: root.open && ready
            Component.onCompleted: { ready = true; keys.forceActiveFocus(); }
            screen: fs.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:sharepicker"
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"
            mask: root.open ? null : noInput
            Region { id: noInput }
            onShownChanged: if (shown) keys.forceActiveFocus()

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: win.shown ? 0.35 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            }

            Item {
                id: keys
                focus: true
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Escape) root.cancel();
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) root.share();
                    else {
                        const t = { "1": "screens", "2": "windows", "3": "workspaces", "4": "region" }[e.text];
                        if (t) root.tab = t; else return;
                    }
                    e.accepted = true;
                }
            }

            Rectangle {
                id: dlg
                anchors.centerIn: parent
                width: Theme.s(860)
                height: dlgCol.implicitHeight
                radius: Theme.radiusWindow
                color: Theme.layer1
                border.width: 1; border.color: Theme.line
                opacity: win.shown ? 1 : 0
                scale: win.shown || Theme.reduceMotion ? 1 : 0.96
                Behavior on opacity { NumberAnimation { duration: Theme.ms(win.shown ? 200 : 140) } }
                Behavior on scale { Anim { duration: Theme.ms(win.shown ? 300 : 160) } }

                Column {
                    id: dlgCol
                    width: parent.width

                    // ---------- header ----------
                    Item {
                        width: parent.width
                        height: Theme.s(38) + Theme.s(30)
                        Rectangle {
                            id: badge
                            x: Theme.s(20); y: Theme.s(18)
                            width: Theme.s(38); height: width; radius: Theme.s(10)
                            color: Theme.primaryContainer
                            Icon { anchors.centerIn: parent; text: "screen_share"; fill: true; size: Theme.s(20); color: Theme.primary }
                        }
                        Column {
                            anchors { left: badge.right; leftMargin: Theme.s(12); right: close.left; verticalCenter: badge.verticalCenter }
                            Label { text: "Share your screen"; color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.DemiBold }
                            Label { width: parent.width; text: "Pick what the app will see. Nothing is shared until you press Share."; color: Theme.textDim; font.pixelSize: Theme.s(12); elide: Text.ElideRight }
                        }
                        BarButton {
                            id: close
                            anchors { right: parent.right; rightMargin: Theme.s(20); verticalCenter: badge.verticalCenter }
                            implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
                            tooltip: "Cancel"
                            Icon { text: "close"; size: Theme.s(18); color: Theme.textDim }
                            onClicked: root.cancel()
                        }
                    }

                    // ---------- tabs ----------
                    Item {
                        width: parent.width; height: tabs.height
                        Segmented {
                            id: tabs
                            x: Theme.s(20)
                            implicitHeight: Theme.s(36)
                            value: root.tab
                            options: [
                                { value: "screens", label: "Screens", icon: "desktop_windows", hint: "1" },
                                { value: "windows", label: "Windows", icon: "select_window", hint: "2" },
                                { value: "workspaces", label: "Workspaces", icon: "space_dashboard", hint: "3" },
                                { value: "region", label: "Region", icon: "crop_free", hint: "4" }
                            ]
                            onPicked: v => root.tab = v
                        }
                    }

                    // ---------- content ----------
                    Item {
                        id: body
                        width: parent.width
                        height: Theme.s(420) + Theme.s(32)
                        clip: true
                        readonly property real innerW: width - Theme.s(40)

                        // Screens: as they sit on the desktop (Arrange), numbered like Display → Order
                        SharePane {
                            current: root.tab === "screens"
                            x: Theme.s(20); y: Theme.s(16)
                            width: body.innerW; height: body.height - Theme.s(32)
                            Row {
                                id: screenRow
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Theme.s(30)
                                spacing: Theme.s(20)
                                readonly property real cardW: Math.min(Theme.s(340), (parent.width - spacing * Math.max(0, root.outputs.length - 1)) / Math.max(1, root.outputs.length))
                                readonly property real tallest: Math.max(0, ...root.outputs.map(o => cardW * o.h / o.w))
                                Repeater {
                                    model: root.outputs
                                    delegate: Item {
                                        id: scr
                                        required property var modelData
                                        readonly property bool selected: root.screenSel === modelData.name
                                        readonly property var info: root.monitorInfo(modelData.name)
                                        width: screenRow.cardW
                                        height: screenRow.tallest + Theme.s(8) + label.height + Theme.s(10)
                                        Item {
                                            id: shotBox
                                            width: parent.width
                                            height: width * scr.modelData.h / scr.modelData.w
                                            y: screenRow.tallest - height + (scrMouse.containsMouse && !Theme.reduceMotion ? -Theme.s(2) : 0)
                                            Behavior on y { Anim { duration: Theme.ms(250) } }
                                            Rectangle {
                                                anchors { fill: parent; margins: -Theme.s(4) }
                                                radius: Theme.s(12)
                                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.15)
                                                opacity: scr.selected ? 1 : 0
                                                Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
                                            }
                                            ClippingRectangle {
                                                anchors.fill: parent
                                                radius: Theme.s(8)
                                                color: Theme.layer3
                                                ScreencopyView {
                                                    anchors.fill: parent
                                                    captureSource: win.shown ? Quickshell.screens.find(s => s.name === scr.modelData.name) ?? null : null
                                                    live: true
                                                    opacity: hasContent ? 1 : 0
                                                    Behavior on opacity { NumberAnimation { duration: Theme.ms(180) } }
                                                }
                                                Label {
                                                    anchors.centerIn: parent
                                                    text: Screens.numberOf(scr.modelData.name) || ""
                                                    color: Theme.textHi
                                                    font.pixelSize: Theme.s(30); font.weight: Font.DemiBold
                                                    style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.6)
                                                }
                                                Rectangle {
                                                    x: Theme.s(8); y: Theme.s(8)
                                                    width: liveRow.implicitWidth + Theme.s(14); height: Theme.s(18)
                                                    radius: Theme.s(5)
                                                    color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.7)
                                                    Row {
                                                        id: liveRow
                                                        anchors.centerIn: parent
                                                        spacing: Theme.s(5)
                                                        Rectangle {
                                                            width: Theme.s(6); height: width; radius: width / 2
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            color: Theme.error
                                                            SequentialAnimation on opacity {
                                                                running: win.shown && !Theme.reduceMotion
                                                                loops: Animation.Infinite
                                                                NumberAnimation { to: 0.3; duration: 700 }
                                                                NumberAnimation { to: 1; duration: 700 }
                                                            }
                                                        }
                                                        Label { text: "LIVE"; color: Theme.textHi; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold }
                                                    }
                                                }
                                                Rectangle {
                                                    anchors { right: parent.right; top: parent.top; margins: Theme.s(8) }
                                                    width: Theme.s(24); height: width; radius: width / 2
                                                    color: Theme.primary
                                                    visible: scr.selected
                                                    Icon { anchors.centerIn: parent; text: "check"; fill: true; size: Theme.s(16); color: Theme.textOnPrimary }
                                                }
                                            }
                                            Rectangle {
                                                anchors.fill: parent
                                                radius: Theme.s(8)
                                                color: "transparent"
                                                border.width: Theme.s(2)
                                                border.color: scr.selected ? Theme.primary : Theme.outlineDim
                                                Behavior on border.color { ColorAnim { duration: 200 } }
                                            }
                                            MouseArea {
                                                id: scrMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.screenSel = scr.modelData.name
                                            }
                                        }
                                        // Monitor stand
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: screenRow.tallest + Theme.s(2)
                                            width: Theme.s(44); height: Theme.s(6)
                                            bottomLeftRadius: Theme.s(3); bottomRightRadius: Theme.s(3)
                                            color: Theme.outlineDim
                                        }
                                        Label {
                                            id: label
                                            width: parent.width
                                            y: screenRow.tallest + Theme.s(18)
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            textFormat: Text.StyledText
                                            font.pixelSize: Theme.s(12)
                                            color: Theme.text
                                            text: (scr.info?.model || scr.modelData.name) + (scr.modelData.name === Screens.mainName ? " · main" : "")
                                                + ` <font color="${Theme.textDim}">· ${scr.modelData.name} · ${scr.info?.width ?? scr.modelData.w}×${scr.info?.height ?? scr.modelData.h}</font>`
                                        }
                                    }
                                }
                            }
                        }

                        // Windows: grouped by workspace
                        SharePane {
                            current: root.tab === "windows"
                            x: Theme.s(20)
                            width: body.innerW; height: body.height
                            Flickable {
                                anchors.fill: parent
                                contentHeight: winCol.implicitHeight + Theme.s(32)
                                boundsBehavior: Flickable.StopAtBounds
                                Column {
                                    id: winCol
                                    y: Theme.s(16)
                                    width: parent.width
                                    // Groups { label, items } per workspace; the ones Hyprland doesn't place, at the end
                                    readonly property var groups: {
                                        const map = new Map();
                                        for (const w of root.request?.windows ?? []) {
                                            const t = root.toplevel(w.address);
                                            const ws = t?.workspace;
                                            const key = ws ? (ws.id > 0 ? ws.id : 1e6 - ws.id) : 2e6;
                                            if (!map.has(key)) map.set(key, { key, label: ws ? (ws.id > 0 ? "Workspace " + ws.id : ws.name.replace(/^special:/, "")) : "Other windows", items: [] });
                                            map.get(key).items.push({ w, t });
                                        }
                                        return [...map.values()].sort((a, b) => a.key - b.key);
                                    }
                                    Label {
                                        visible: winCol.groups.length === 0
                                        width: parent.width; topPadding: Theme.s(60)
                                        horizontalAlignment: Text.AlignHCenter
                                        text: "No windows can be shared"
                                        color: Theme.textDim
                                    }
                                    Repeater {
                                        model: winCol.groups
                                        delegate: Column {
                                            id: group
                                            required property var modelData
                                            width: winCol.width
                                            bottomPadding: Theme.s(16)
                                            Label {
                                                text: group.modelData.label.toUpperCase()
                                                color: Theme.outline
                                                font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.6)
                                                leftPadding: Theme.s(2); topPadding: Theme.s(4); bottomPadding: Theme.s(8)
                                            }
                                            Grid {
                                                columns: 4
                                                spacing: Theme.s(12)
                                                Repeater {
                                                    model: group.modelData.items
                                                    delegate: ShareCard {
                                                        id: wc
                                                        required property var modelData
                                                        width: (winCol.width - Theme.s(36)) / 4
                                                        selected: root.windowSel === modelData.w.handle
                                                        title: root.appName(modelData.w.class)
                                                        subtitle: modelData.w.title
                                                        icon: AppIcons.forApp(modelData.t ? AppIcons.appIdOf(modelData.t) : modelData.w.class)
                                                        onPicked: root.windowSel = modelData.w.handle
                                                        AppIcon {
                                                            anchors.centerIn: parent
                                                            visible: !shot.hasContent
                                                            size: Theme.s(36)
                                                            source: wc.icon
                                                            fallback: "select_window"
                                                        }
                                                        ScreencopyView {
                                                            id: shot
                                                            readonly property real k: sourceSize.width > 0 ? Math.min(parent.width / sourceSize.width, parent.height / sourceSize.height) : 0
                                                            anchors.centerIn: parent
                                                            width: sourceSize.width * k; height: sourceSize.height * k
                                                            captureSource: win.shown && root.tab === "windows" ? wc.modelData.t?.wayland ?? null : null
                                                            live: false
                                                            opacity: hasContent ? 1 : 0
                                                            Behavior on opacity { NumberAnimation { duration: Theme.ms(180) } }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Workspaces: preview like the Overview (monitor wallpaper + windows)
                        SharePane {
                            current: root.tab === "workspaces"
                            x: Theme.s(20)
                            width: body.innerW; height: body.height
                            Flickable {
                                anchors.fill: parent
                                contentHeight: wsGrid.implicitHeight + Theme.s(36)
                                boundsBehavior: Flickable.StopAtBounds
                                Label {
                                    visible: root.workspaces.length === 0
                                    width: parent.width; topPadding: Theme.s(76)
                                    horizontalAlignment: Text.AlignHCenter
                                    text: "No workspaces can be shared"
                                    color: Theme.textDim
                                }
                                Grid {
                                    id: wsGrid
                                    y: Theme.s(16) + Theme.s(3)
                                    columns: 3
                                    spacing: Theme.s(12)
                                    Repeater {
                                        model: root.workspaces
                                        delegate: ShareCard {
                                            id: wsc
                                            required property var modelData
                                            readonly property var out: (root.request?.outputs ?? []).find(o => o.name === modelData.outputs[0]) ?? null
                                            readonly property var wins: Hyprland.toplevels.values.filter(t => t.workspace?.name === modelData.name)
                                            readonly property real k: out ? Math.max((width - Theme.s(12)) / out.w, previewHeight / out.h) : 0
                                            width: (body.innerW - Theme.s(24)) / 3
                                            previewHeight: Theme.s(120)
                                            selected: root.workspaceSel === modelData.id
                                            title: /^\d+$/.test(modelData.name) ? "Workspace " + modelData.name : modelData.name
                                            subtitle: [...new Set(wins.map(t => root.appName(AppIcons.appIdOf(t))))].join(", ")
                                                + (out ? (wins.length ? " · " : "") + (root.monitorInfo(out.name)?.model || out.name) : "")
                                            onPicked: root.workspaceSel = modelData.id
                                            Image {
                                                anchors.fill: parent
                                                source: wsc.out ? Paths.fileUrl(IiConfig.displayFor(wsc.out.name)) : ""
                                                sourceSize.width: width * 2
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                            }
                                            Repeater {
                                                model: wsc.out ? wsc.wins : []
                                                delegate: Rectangle {
                                                    id: wsWin
                                                    required property HyprlandToplevel modelData
                                                    readonly property var ipc: modelData.lastIpcObject ?? ({})
                                                    // Centered like the wallpaper (PreserveAspectCrop)
                                                    x: ((ipc.at?.[0] ?? 0) - wsc.out.x) * wsc.k + (parent.width - wsc.out.w * wsc.k) / 2
                                                    y: ((ipc.at?.[1] ?? 0) - wsc.out.y) * wsc.k + (parent.height - wsc.out.h * wsc.k) / 2
                                                    width: Math.max(Theme.s(8), (ipc.size?.[0] ?? 0) * wsc.k)
                                                    height: Math.max(Theme.s(8), (ipc.size?.[1] ?? 0) * wsc.k)
                                                    radius: Theme.s(3)
                                                    color: Theme.layer3
                                                    border.width: 1; border.color: Theme.line
                                                    clip: true
                                                    ScreencopyView {
                                                        anchors.fill: parent
                                                        captureSource: win.shown && root.tab === "workspaces" ? wsWin.modelData.wayland : null
                                                        live: false
                                                        opacity: hasContent ? 1 : 0
                                                        Behavior on opacity { NumberAnimation { duration: Theme.ms(180) } }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Region: drawn with the same selector as screenshots (Super+Shift+S)
                        SharePane {
                            current: root.tab === "region"
                            x: Theme.s(20); y: Theme.s(16)
                            width: body.innerW; height: body.height - Theme.s(32)
                            Column {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Theme.s(40)
                                spacing: Theme.s(14)
                                ClippingRectangle {
                                    id: art
                                    readonly property var out: root.region ? (root.request?.outputs ?? []).find(o => o.name === root.region.output) ?? null : null
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Theme.s(420); height: Theme.s(200)
                                    radius: Theme.radiusCard
                                    color: Theme.layer3
                                    Image {
                                        id: artBg
                                        anchors.fill: parent
                                        source: Paths.fileUrl(IiConfig.displayFor(root.region?.output ?? Screens.focused?.name ?? ""))
                                        sourceSize.width: width * 2
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                    }
                                    // The chosen region over its monitor (or an example if there's none yet)
                                    Item {
                                        id: rect
                                        readonly property real k: art.out ? Math.max(art.width / art.out.w, art.height / art.out.h) : 0
                                        x: art.out ? root.region.x * k + (art.width - art.out.w * k) / 2 : art.width * 0.26
                                        y: art.out ? root.region.y * k + (art.height - art.out.h * k) / 2 : art.height * 0.22
                                        width: art.out ? root.region.w * k : art.width * 0.46
                                        height: art.out ? root.region.h * k : art.height * 0.52
                                        Rectangle { anchors.fill: parent; radius: Theme.s(4); color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.08) }
                                        Shape {
                                            anchors.fill: parent
                                            preferredRendererType: Shape.CurveRenderer
                                            ShapePath {
                                                strokeColor: Theme.primary
                                                strokeWidth: Theme.s(2)
                                                strokeStyle: ShapePath.DashLine
                                                dashPattern: [3, 2]
                                                fillColor: "transparent"
                                                PathRectangle { x: 1; y: 1; width: rect.width - 2; height: rect.height - 2; radius: Theme.s(4) }
                                            }
                                        }
                                    }
                                }
                                Rectangle {
                                    visible: !!root.region
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: sizeLabel.implicitWidth + Theme.s(12); height: Theme.s(20)
                                    radius: Theme.s(4)
                                    color: Theme.primaryContainer
                                    Label {
                                        id: sizeLabel
                                        anchors.centerIn: parent
                                        text: root.region ? `${root.region.w}×${root.region.h} · ${root.region.output}` : ""
                                        color: Theme.textOnPrimaryContainer
                                        font.family: Theme.fontMono; font.pixelSize: Theme.s(11)
                                    }
                                }
                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Theme.s(440)
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    color: Theme.textDim
                                    lineHeight: 1.15
                                    text: "The picker hides and you draw the area with the same region selector as screenshots (Super+Shift+S). It comes back to confirm."
                                }
                                ActionButton {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    implicitHeight: Theme.s(34)
                                    icon: "crop_free"
                                    text: root.region ? "Draw another region" : "Draw a region"
                                    onClicked: root.drawRegion()
                                }
                            }
                        }
                    }

                    // ---------- footer ----------
                    Rectangle { width: parent.width; height: 1; color: Theme.line }
                    Item {
                        width: parent.width
                        height: Theme.s(34) + Theme.s(28)
                        Switch {
                            id: rememberSwitch
                            x: Theme.s(20)
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -Theme.s(2)
                            checked: root.remember
                            onToggled: root.remember = !root.remember
                        }
                        Column {
                            anchors { left: rememberSwitch.right; leftMargin: Theme.s(10); verticalCenter: rememberSwitch.verticalCenter }
                            Label { text: "Remember for this app"; color: Theme.text }
                            Label { text: "Next time it shares the same thing without asking"; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                        }
                        Row {
                            anchors { right: parent.right; rightMargin: Theme.s(20); verticalCenter: rememberSwitch.verticalCenter }
                            spacing: Theme.s(10)
                            ActionButton { implicitHeight: Theme.s(34); padding: Theme.s(16); text: "Cancel"; onClicked: root.cancel() }
                            ActionButton {
                                implicitHeight: Theme.s(34); padding: Theme.s(16)
                                primary: true
                                icon: "screen_share"
                                text: "Share"
                                enabled: !!root.selection
                                onClicked: root.share()
                            }
                        }
                    }
                }
            }
        }
    }
}
