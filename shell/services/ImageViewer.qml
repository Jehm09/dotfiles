pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets

// Image viewer (e.g. from the clipboard): one floating window per image ("Shell Image"; the rules in
// Shortcuts.qml float and center it). Drag the top bar (or Super+drag) to move it, rotate it
// by 90° (button or R), close it with Esc, Super+Q or the button.
// Display only: it saves nothing (the image is already decoded in $XDG_RUNTIME_DIR, which lives in RAM).
Singleton {
    id: root
    property var paths: []
    function show(p) { if (p && !paths.includes(p)) paths = [...paths, p]; }
    function close(p) { paths = paths.filter(x => x !== p); }

    Variants {
        model: root.paths
        FloatingWindow {
            id: w
            required property string modelData
            readonly property var screenSize: Screens.focused ?? Screens.main
            // Size as shown: rotated sideways, width and height swap
            readonly property int imgW: stage.sideways ? pic.implicitHeight : pic.implicitWidth
            readonly property int imgH: stage.sideways ? pic.implicitWidth : pic.implicitHeight
            // Real size if it fits; otherwise whatever fits in 75 % of the screen
            readonly property real fit: imgW > 0
                ? Math.min(1, (screenSize?.width ?? 2560) * 0.75 / imgW, (screenSize?.height ?? 1440) * 0.75 / imgH) : 1
            title: "Shell Image"
            implicitWidth: Math.max(Theme.s(360), Math.round(imgW * fit))
            implicitHeight: Math.max(Theme.s(260), Math.round(imgH * fit) + titleBar.height)
            // On rotate, the window takes the new size without moving its center (Hyprland resizes it: it floats)
            function refit() { Quickshell.execDetached([Paths.scripts + "/images/viewer-refit.sh", String(implicitWidth), String(implicitHeight)]); }
            minimumSize: Qt.size(Theme.s(240), Theme.s(180))
            visible: true
            color: Theme.bg
            onClosed: root.close(w.modelData)

            // ---------- title bar ----------
            Item {
                id: titleBar
                z: 5
                width: parent.width; height: Theme.s(40)
                WindowDragArea {}
                Row {
                    x: Theme.s(14); anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.s(10)
                    Icon { text: "image"; color: Theme.primary; size: Theme.s(18); anchors.verticalCenter: parent.verticalCenter }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Image"; color: Theme.textHi; font.pixelSize: Theme.s(13.5); font.weight: Font.DemiBold }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: `/  ${w.imgW} × ${w.imgH}`; color: Theme.textDim; font.pixelSize: Theme.s(13) }
                }
                WinButton {
                    anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                    icon: "close"; danger: true; onClicked: root.close(w.modelData)
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
            }

            Item {
                id: stage
                anchors { top: titleBar.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
                clip: true
                focus: true
                Keys.onEscapePressed: root.close(w.modelData)
                Keys.onPressed: e => { if (e.key === Qt.Key_R) stage.rotate(); }
                property real zoom: 1
                // Quarter turns clockwise; sideways it fits with width and height swapped
                property int turns: 0
                readonly property bool sideways: turns % 2 === 1
                function rotate() { turns++; reset(); w.refit(); }
                function reset() { zoom = 1; pic.x = Qt.binding(() => (stage.width - pic.width) / 2); pic.y = Qt.binding(() => (stage.height - pic.height) / 2); }

                Image {
                    id: pic
                    source: "file://" + w.modelData
                    // Synchronous: the window is born with the image size (already decoded in RAM)
                    asynchronous: false
                    smooth: true
                    mipmap: true
                    fillMode: Image.PreserveAspectFit
                    // Fit to the window; the wheel zooms in (up to 8×) and dragging moves it
                    readonly property real base: implicitWidth > 0 ? Math.min(stage.width / (stage.sideways ? implicitHeight : implicitWidth),
                        stage.height / (stage.sideways ? implicitWidth : implicitHeight)) : 1
                    width: implicitWidth * base * stage.zoom
                    height: implicitHeight * base * stage.zoom
                    x: (stage.width - width) / 2
                    y: (stage.height - height) / 2
                    opacity: status === Image.Ready ? 1 : 0
                    rotation: stage.turns * 90
                    Behavior on opacity { NumberAnimation { duration: Theme.ms(180) } }
                    Behavior on rotation { Anim { duration: Theme.ms(260) } }
                }
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: e => {
                        const z = Math.max(1, Math.min(8, stage.zoom * (e.angleDelta.y > 0 ? 1.15 : 1 / 1.15)));
                        if (z === 1) { stage.reset(); return; }
                        // Zoom toward the pointer
                        const px = e.x - pic.x, py = e.y - pic.y, k = z / stage.zoom;
                        stage.zoom = z;
                        pic.x = e.x - px * k;
                        pic.y = e.y - py * k;
                    }
                }
                DragHandler { target: stage.zoom > 1 ? pic : null; cursorShape: stage.zoom > 1 ? Qt.ClosedHandCursor : Qt.ArrowCursor }
                TapHandler { acceptedButtons: Qt.LeftButton; onDoubleTapped: stage.reset() }
                HoverHandler { id: hover }
            }

            // Bar that appears on hover
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.s(12) }
                width: bar.implicitWidth + Theme.s(12); height: Theme.s(40)
                radius: Theme.radiusCard
                color: Theme.layer1
                border.width: 1; border.color: Theme.line
                // The buttons cover the image's HoverHandler: the bar tracks its own hover
                opacity: hover.hovered || barHover.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
                HoverHandler { id: barHover }
                Row {
                    id: bar
                    anchors.centerIn: parent
                    spacing: Theme.s(4)
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: Theme.s(6); rightPadding: Theme.s(6)
                        text: `${w.imgW} × ${w.imgH}`
                            + (stage.zoom > 1 ? ` · ${Math.round(stage.zoom * 100)}%` : "")
                        color: Theme.textDim; font.pixelSize: Theme.s(12)
                    }
                    BarButton {
                        implicitHeight: Theme.s(30); padding: Theme.s(9); baseColor: Theme.layer2
                        tooltip: "Rotate (R)"
                        Icon { text: "rotate_right"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: stage.rotate()
                    }
                    BarButton {
                        implicitHeight: Theme.s(30); padding: Theme.s(9); baseColor: Theme.layer2
                        tooltip: "Copy the image"
                        Icon { text: "content_copy"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        // Rotated: copied as shown
                        onClicked: Quickshell.execDetached(stage.turns % 4 === 0 ? ["bash", "-c", "wl-copy < \"$1\"", "_", w.modelData]
                            : ["bash", "-c", "magick \"$1\" -rotate \"$2\" png:- | wl-copy --type image/png", "_", w.modelData, String(stage.turns % 4 * 90)])
                    }
                    BarButton {
                        implicitHeight: Theme.s(30); padding: Theme.s(9); baseColor: Theme.layer2
                        tooltip: "Open in your image viewer"
                        Icon { text: "open_in_new"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: Quickshell.execDetached(["xdg-open", w.modelData])
                    }
                    BarButton {
                        implicitHeight: Theme.s(30); padding: Theme.s(9); baseColor: Theme.layer2
                        tooltip: "Close (Esc)"
                        Icon { text: "close"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: root.close(w.modelData)
                    }
                }
            }
        }
    }
}
