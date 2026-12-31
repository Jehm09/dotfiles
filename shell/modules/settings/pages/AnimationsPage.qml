pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Hyprland and shell animations. Every change is written and applied live (see services/HyprAnimations).
Page {
    id: page
    title: "Animations"
    description: "Windows, workspaces and shell motion. Written to Hyprland live."
    readonly property var a: Config.options.animations
    readonly property list<real> easing: [...a.curvePoints, 1, 1]

    function set(key, value) { a[key] = value; applyLater.restart(); }
    Timer { id: applyLater; interval: 250; onTriggered: HyprAnimations.apply() }

    readonly property var curveNames: ({ emphasizedDecel: "Decel", expressiveDefaultSpatial: "Bouncy", standardDecel: "Standard", linear: "Linear", custom: "Custom" })
    function pickCurve(name) {
        a.curvePoints = HyprAnimations.curves[name];
        set("curve", name);
    }

    // ---------- preview ----------
    Section {
        icon: "play_circle"; title: "Preview"
        actions: [
            BarButton {
                implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Icon { text: "replay"; size: Theme.s(16); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                Label { text: "Play"; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
                onClicked: demo.play()
            }
        ]

        Item { width: parent.width; height: Theme.s(12) }
        // Miniature desktop: a window opens and then the workspace changes, with the values below
        Rectangle {
            id: demo
            width: parent.width
            height: Theme.s(220)
            radius: Theme.radiusControl
            color: Theme.bg
            border.width: 1; border.color: Theme.line
            clip: true

            readonly property real topY: Theme.s(22)
            readonly property real pad: Theme.s(14)
            readonly property real winW: (width - pad * 3) / 2
            readonly property real winH: height - topY - pad
            readonly property string inStyle: page.a.windowsIn
            readonly property string wsStyle: page.a.workspaces
            readonly property bool on: page.a.enabled

            function play() { run.stop(); run.start(); }
            Component.onCompleted: play()

            Rectangle { width: parent.width; height: Theme.s(14); color: Theme.layer2 }

            Item {
                id: ws1
                width: demo.width; height: demo.height
                property real tx: 0; property real ty: 0
                transform: Translate { x: ws1.tx; y: ws1.ty }
                Rectangle { x: demo.pad; y: demo.topY; width: demo.winW; height: demo.winH; radius: Theme.radiusSmall; color: Theme.layer3; border.width: 1; border.color: Theme.line }
                Rectangle {
                    id: newWin
                    property real tx: 0
                    x: demo.pad * 2 + demo.winW; y: demo.topY; width: demo.winW; height: demo.winH
                    radius: Theme.radiusSmall; color: Theme.layer4; border.width: 1; border.color: Theme.primary
                    transform: Translate { x: newWin.tx }
                }
            }
            Item {
                id: ws2
                width: demo.width; height: demo.height
                property real tx: demo.width; property real ty: 0
                transform: Translate { x: ws2.tx; y: ws2.ty }
                Rectangle { x: demo.pad; y: demo.topY; width: demo.width - demo.pad * 2; height: demo.winH; radius: Theme.radiusSmall; color: Theme.primaryContainer; opacity: 0.8 }
            }

            SequentialAnimation {
                id: run
                ScriptAction { script: {
                    ws1.tx = 0; ws1.ty = 0; ws1.opacity = 1;
                    ws2.tx = demo.width; ws2.ty = 0; ws2.opacity = 1;
                    newWin.opacity = 0; newWin.scale = 1; newWin.tx = 0;
                    curveBall.t = 0;
                } }
                PauseAnimation { duration: 350 }
                // Open window
                ParallelAnimation {
                    NumberAnimation { target: newWin; property: "opacity"; from: 0; to: 1; duration: demo.on ? page.a.windowsInMs : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: page.easing }
                    NumberAnimation { target: newWin; property: "scale"; from: demo.inStyle === "popin" ? 0.8 : 1; to: 1; duration: demo.on ? page.a.windowsInMs : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: page.easing }
                    NumberAnimation { target: newWin; property: "tx"; from: demo.inStyle === "slide" ? demo.winW : 0; to: 0; duration: demo.on ? page.a.windowsInMs : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: page.easing }
                    NumberAnimation { target: curveBall; property: "t"; from: 0; to: 1; duration: Math.max(400, page.a.windowsInMs) }
                }
                PauseAnimation { duration: 500 }
                // Change workspace
                ParallelAnimation {
                    NumberAnimation { target: ws1; property: "tx"; from: 0; duration: demo.on ? page.a.workspacesMs : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: page.easing
                        to: demo.wsStyle === "slide" ? -demo.width : demo.wsStyle === "slidefade" ? -demo.width * 0.2 : 0 }
                    NumberAnimation { target: ws2; property: "tx"; duration: demo.on ? page.a.workspacesMs : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: page.easing; to: 0
                        from: demo.wsStyle === "slide" ? demo.width : demo.wsStyle === "slidefade" ? demo.width * 0.2 : 0 }
                    NumberAnimation { target: ws1; property: "ty"; from: 0; duration: demo.on ? page.a.workspacesMs : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: page.easing
                        to: demo.wsStyle === "slidevert" ? -demo.height : demo.wsStyle === "slidefadevert" ? -demo.height * 0.2 : 0 }
                    NumberAnimation { target: ws2; property: "ty"; to: 0; duration: demo.on ? page.a.workspacesMs : 0; easing.type: Easing.BezierSpline; easing.bezierCurve: page.easing
                        from: demo.wsStyle === "slidevert" ? demo.height : demo.wsStyle === "slidefadevert" ? demo.height * 0.2 : 0 }
                    NumberAnimation { target: ws1; property: "opacity"; from: 1; duration: demo.on ? page.a.workspacesMs : 0
                        to: ["fade", "slidefade", "slidefadevert"].includes(demo.wsStyle) ? 0 : 1 }
                    NumberAnimation { target: ws2; property: "opacity"; to: 1; duration: demo.on ? page.a.workspacesMs : 0
                        from: ["fade", "slidefade", "slidefadevert"].includes(demo.wsStyle) ? 0 : 1 }
                }
            }
        }
        SettingRow {
            label: "Preset"; description: "Starting point; every value stays editable"
            Row {
                spacing: Theme.s(10)
                Segmented {
                    anchors.verticalCenter: parent.verticalCenter
                    options: [{ value: "calm", label: "Calm" }, { value: "default", label: "Current" }, { value: "snappy", label: "Snappy" }, { value: "off", label: "Off" }]
                    value: page.a.enabled ? page.a.preset : "off"
                    onPicked: v => { HyprAnimations.applyPreset(v); applyLater.restart(); }
                }
                // All defaults: presets, styles, curve, dimming and shell speed
                ActionButton { anchors.verticalCenter: parent.verticalCenter; icon: "restart_alt"; text: "Reset"; onClicked: { HyprAnimations.reset(); applyLater.restart(); } }
            }
        }
    }

    // ---------- windows ----------
    Section {
        icon: "select_window"; title: "Windows"
        SettingRow { divider: false; label: "Open"; description: "windowsIn"
            Row { spacing: Theme.s(16)
                Segmented { anchors.verticalCenter: parent.verticalCenter
                    options: [{ value: "popin", label: "Pop in" }, { value: "slide", label: "Slide" }, { value: "fade", label: "Fade" }]
                    value: page.a.windowsIn; onPicked: v => page.set("windowsIn", v) }
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; value: page.a.windowsInMs; from: 100; to: 800; stepSize: 10; suffix: " ms"; onMoved: v => page.set("windowsInMs", v) } } }
        SettingRow { label: "Close"; description: "windowsOut"
            Row { spacing: Theme.s(16)
                Segmented { anchors.verticalCenter: parent.verticalCenter
                    options: [{ value: "popin", label: "Pop out" }, { value: "slide", label: "Slide" }, { value: "fade", label: "Fade" }]
                    value: page.a.windowsOut; onPicked: v => page.set("windowsOut", v) }
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; value: page.a.windowsOutMs; from: 100; to: 800; stepSize: 10; suffix: " ms"; onMoved: v => page.set("windowsOutMs", v) } } }
        SettingRow { label: "Move & resize"; description: "windowsMove"
            Row { spacing: Theme.s(16)
                Dropdown { anchors.verticalCenter: parent.verticalCenter
                    options: [{ value: "slide", label: "Slide · " + (page.curveNames[page.a.curve] ?? "Custom") }, { value: "off", label: "Instant" }]
                    value: page.a.windowsMove; onPicked: v => page.set("windowsMove", v) }
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; enabled: page.a.windowsMove !== "off"; opacity: enabled ? 1 : 0.45
                    value: page.a.windowsMoveMs; from: 100; to: 800; stepSize: 10; suffix: " ms"; onMoved: v => page.set("windowsMoveMs", v) } } }
        SettingRow { label: "Dim inactive windows"; description: Math.round(page.a.dimStrength * 100) + "%"
            Row {
                spacing: Theme.s(16)
                ValueSlider { visible: page.a.dimInactive; value: page.a.dimStrength; from: 0; to: 0.4; stepSize: 0.01; suffix: "%"; displayFactor: 100
                    onMoved: v => page.set("dimStrength", Math.round(v * 100) / 100); anchors.verticalCenter: parent.verticalCenter }
                Switch { checked: page.a.dimInactive; onToggled: page.set("dimInactive", !page.a.dimInactive); anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }

    // ---------- workspaces ----------
    Section {
        icon: "view_carousel"; title: "Workspaces"
        SettingRow { divider: false; label: "Switch"; description: "workspaces"
            Row { spacing: Theme.s(16)
                Segmented { anchors.verticalCenter: parent.verticalCenter
                    options: [{ value: "slide", label: "Slide" }, { value: "slidevert", label: "Vertical" }, { value: "slidefade", label: "Slide + fade" }, { value: "slidefadevert", label: "Vertical + fade" }, { value: "fade", label: "Fade" }]
                    value: page.a.workspaces; onPicked: v => page.set("workspaces", v) }
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; value: page.a.workspacesMs; from: 150; to: 1000; stepSize: 10; suffix: " ms"; onMoved: v => page.set("workspacesMs", v) } } }
        SettingRow { label: "Scratchpad"; description: "specialWorkspace · Super S"
            Segmented { options: [{ value: "top", label: "From top" }, { value: "fade", label: "Fade" }]
                value: page.a.scratchpad; onPicked: v => page.set("scratchpad", v) } }
    }

    // ---------- curve ----------
    Section {
        icon: "conversion_path"; title: "Curve"
        Item {
            width: parent.width
            height: editor.height + Theme.s(28)

            // Bezier editor: both control points are draggable; the vertical range leaves room to see the bounce
            Item {
                id: editor
                x: 0; y: Theme.s(14)
                width: Theme.s(210); height: Theme.s(240)
                readonly property real unit: Theme.s(150)
                readonly property real ox: Theme.s(30)
                readonly property real oy: Theme.s(195)
                readonly property var p: page.a.curvePoints
                function px(x) { return ox + x * unit; }
                function py(y) { return oy - y * unit; }
                function setPoint(i, mx, my) {
                    const pts = [...p];
                    pts[i * 2] = Math.round(Math.max(0, Math.min(1, (mx - ox) / unit)) * 100) / 100;
                    pts[i * 2 + 1] = Math.round(Math.max(-0.5, Math.min(1.6, (oy - my) / unit)) * 100) / 100;
                    page.a.curvePoints = pts;
                    page.set("curve", "custom");
                }

                Rectangle { anchors.fill: parent; radius: Theme.radiusControl; color: Theme.layer2 }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { strokeColor: Theme.line; strokeWidth: 1; fillColor: "transparent"
                        startX: editor.px(0); startY: editor.py(0); PathLine { x: editor.px(1); y: editor.py(0) } }
                    ShapePath { strokeColor: Theme.line; strokeWidth: 1; fillColor: "transparent"; strokeStyle: ShapePath.DashLine
                        startX: editor.px(0); startY: editor.py(1); PathLine { x: editor.px(1); y: editor.py(1) } }
                    ShapePath { strokeColor: Theme.line; strokeWidth: 1; fillColor: "transparent"
                        startX: editor.px(0); startY: editor.py(0); PathLine { x: editor.px(0); y: editor.py(1) } }
                    ShapePath { strokeColor: Theme.outline; strokeWidth: 1; fillColor: "transparent"
                        startX: editor.px(0); startY: editor.py(0); PathLine { x: editor.px(editor.p[0]); y: editor.py(editor.p[1]) } }
                    ShapePath { strokeColor: Theme.outline; strokeWidth: 1; fillColor: "transparent"
                        startX: editor.px(1); startY: editor.py(1); PathLine { x: editor.px(editor.p[2]); y: editor.py(editor.p[3]) } }
                    ShapePath {
                        strokeColor: Theme.primary; strokeWidth: Theme.s(2.5); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                        startX: editor.px(0); startY: editor.py(0)
                        PathCubic {
                            x: editor.px(1); y: editor.py(1)
                            control1X: editor.px(editor.p[0]); control1Y: editor.py(editor.p[1])
                            control2X: editor.px(editor.p[2]); control2Y: editor.py(editor.p[3])
                        }
                    }
                }
                Repeater {
                    model: 2
                    delegate: Rectangle {
                        id: handle
                        required property int index
                        width: Theme.s(14); height: width; radius: width / 2
                        x: editor.px(editor.p[index * 2]) - width / 2
                        y: editor.py(editor.p[index * 2 + 1]) - height / 2
                        color: drag.pressed || drag.containsMouse ? Theme.primary : Theme.layer4
                        border.width: Theme.s(2); border.color: Theme.primary
                        MouseArea {
                            id: drag
                            anchors.fill: parent; anchors.margins: -Theme.s(6)
                            hoverEnabled: true; preventStealing: true
                            cursorShape: Qt.SizeAllCursor
                            onPositionChanged: m => { if (pressed) { const q = mapToItem(editor, m.x, m.y); editor.setPoint(handle.index, q.x, q.y); } }
                        }
                    }
                }
                // Ball that runs along the curve on Play
                Rectangle {
                    id: curveBall
                    property real t: 0
                    readonly property real bx: 3 * (1 - t) * (1 - t) * t * editor.p[0] + 3 * (1 - t) * t * t * editor.p[2] + t * t * t
                    readonly property real by: 3 * (1 - t) * (1 - t) * t * editor.p[1] + 3 * (1 - t) * t * t * editor.p[3] + t * t * t
                    width: Theme.s(10); height: width; radius: width / 2
                    x: editor.px(bx) - width / 2; y: editor.py(by) - height / 2
                    color: Theme.primary
                    opacity: t > 0 && t < 1 ? 1 : 0.5
                }
            }

            Column {
                anchors { left: editor.right; leftMargin: Theme.s(20); right: parent.right; verticalCenter: editor.verticalCenter }
                spacing: Theme.s(12)
                Rectangle {
                    width: parent.width; height: Theme.s(36)
                    radius: Theme.radiusControl; color: Theme.layer2; border.width: 1; border.color: Theme.line
                    Label { x: Theme.s(12); anchors.verticalCenter: parent.verticalCenter; text: page.a.curve === "custom" ? "Custom" : page.a.curve; color: Theme.text; font.pixelSize: Theme.s(12.5) }
                    Label { anchors { right: parent.right; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                        text: page.a.curvePoints.join(", "); color: Theme.textDim; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5) }
                }
                Segmented {
                    options: [{ value: "emphasizedDecel", label: "Decel" }, { value: "expressiveDefaultSpatial", label: "Bouncy" }, { value: "standardDecel", label: "Standard" }, { value: "linear", label: "Linear" }]
                    value: page.a.curve; onPicked: v => page.pickCurve(v)
                }
                Label {
                    width: parent.width; wrapMode: Text.WordWrap
                    text: "Drag the handles to make your own. The same curve drives the shell (panels, popovers) so everything moves alike."
                    color: Theme.textDim; font.pixelSize: Theme.s(12)
                }
            }
        }
    }

    // ---------- shell ----------
    Section {
        icon: "widgets"; title: "Shell"
        SettingRow { divider: false; label: "Panels and popovers"; description: "Bar panels, launcher, menus, volume, notifications and this window. 0% turns their animation off."
            ValueSlider { value: page.a.panelsSpeed; from: 0; to: 200; stepSize: 10; suffix: "%"; onMoved: v => page.a.panelsSpeed = v } }
        SettingRow { label: "Reduce motion"; description: "Panels, popups and the lock screen fade in instead of sliding or zooming"
            Switch { checked: page.a.reduceMotion; onToggled: page.a.reduceMotion = !page.a.reduceMotion } }
    }
}
