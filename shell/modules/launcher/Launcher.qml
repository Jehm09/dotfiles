pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services

// Búsqueda (soltar Super): barra de búsqueda arriba y, debajo, los workspaces si no se escribió nada
// o los resultados si sí. Misma estructura que la de end-4, con la forma del resto del shell.
Scope {
    FocusedScreen { id: fs; shown: Search.open; keep: true }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            // Abierto y ya creado (para que las animaciones de entrada corran al crearse)
            property bool ready: false
            readonly property bool open: Search.open && ready
            Component.onCompleted: { ready = true; init(); }
            screen: fs.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:launcher"
            WlrLayershell.keyboardFocus: Search.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"
            // Cerrado queda creado pero sin mapear (FocusedScreen.keep): se vuelve a mostrar sin rearmarse
            visible: Search.open || content.opacity > 0 || veil.color.a > 0
            // Cerrándose no atrapa clics: lo de abajo responde mientras se desvanece
            mask: Search.open ? null : noInput
            Region { id: noInput }

            function init() {
                Hyprland.refreshToplevels();
                Hyprland.refreshMonitors();
                list.currentIndex = 0;
                list.lastMouse = undefined;
                input.forceActiveFocus();
            }

            Connections {
                target: Search
                function onOpenChanged() { if (Search.open) win.init(); }
                function onResultsChanged() { list.currentIndex = 0; }
            }

            // Velo: oscurece un poco el escritorio; clic afuera cierra
            Rectangle {
                id: veil
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, win.open ? 0.25 : 0)
                Behavior on color { ColorAnim { duration: 200 } }
                MouseArea { anchors.fill: parent; onClicked: Search.open = false }
            }

            Column {
                id: content
                anchors.horizontalCenter: parent.horizontalCenter
                // Settings → Interface → Position: 0 bajo la barra … ~0.4 centrada
                y: Theme.s(Config.options.bar.height) + Theme.s(24)
                    + (win.height - Theme.s(Config.options.bar.height)) * Config.options.launcher.position * 0.6
                    + (win.open || Theme.reduceMotion ? 0 : -Theme.s(16))
                spacing: Theme.s(10)
                opacity: win.open ? 1 : 0
                scale: win.open || Theme.reduceMotion ? 1 : 0.97
                // Al cerrar, un poco más largo y con la curva de salida: en 120 ms se perdían cuadros y se sentía cortado
                Behavior on opacity { NumberAnimation { duration: win.open ? 200 : 170; easing.type: win.open ? Easing.OutCubic : Easing.InOutQuad } }
                Behavior on y { Anim { duration: win.open ? 300 : 200; easing.bezierCurve: win.open ? Theme.curveDecel : Theme.curveAccel } }
                Behavior on scale { Anim { duration: win.open ? 300 : 200; easing.bezierCurve: win.open ? Theme.curveDecel : Theme.curveAccel } }

                // ---------- barra de búsqueda ----------
                Rectangle {
                    id: pill
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Theme.s(620)
                    height: Theme.s(50)
                    radius: Theme.radiusCard
                    color: Theme.layer1
                    border.width: 1
                    border.color: Theme.line
                    MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

                    Icon {
                        id: searchIcon
                        x: Theme.s(16); anchors.verticalCenter: parent.verticalCenter
                        text: ({ clipboard: "content_paste", emoji: "mood", math: "calculate", command: "terminal", web: "travel_explore", action: "bolt", app: "apps" })[Search.mode] ?? "search"
                        color: Theme.primary
                        size: Theme.s(20)
                    }
                    TextInput {
                        id: input
                        anchors { left: searchIcon.right; leftMargin: Theme.s(12); right: tools.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                        color: Theme.textHi
                        selectionColor: Theme.primary
                        selectedTextColor: Theme.textOnPrimary
                        font.family: Theme.font
                        font.pixelSize: Theme.s(16)
                        clip: true
                        text: Search.query
                        onTextEdited: Search.query = text
                        focus: true

                        Keys.onPressed: e => {
                            const n = list.count;
                            if (e.key === Qt.Key_Escape) { Search.open = false; }
                            else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab || (e.key === Qt.Key_N && e.modifiers & Qt.ControlModifier)) {
                                if (n) list.currentIndex = (list.currentIndex + 1) % n;
                            } else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab || (e.key === Qt.Key_P && e.modifiers & Qt.ControlModifier)) {
                                if (n) list.currentIndex = (list.currentIndex - 1 + n) % n;
                            } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                                win.activate(list.currentIndex, e.modifiers & Qt.ShiftModifier);
                            } else if (e.key === Qt.Key_O && e.modifiers & Qt.ControlModifier && Search.mode === "clipboard") {
                                if (list.currentItem?.decoded) win.viewImage(list.currentItem.decoded);
                            } else if (e.key === Qt.Key_Delete && e.modifiers & Qt.ShiftModifier && Search.mode === "clipboard") {
                                const r = Search.results[list.currentIndex];
                                if (r) Search.deleteClip(r.clip);
                            } else return;
                            e.accepted = true;
                        }
                    }
                    Label {
                        anchors { left: input.left; right: tools.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        visible: input.text.length === 0
                        text: "Search, calculate or run"
                        color: Theme.textDim
                        font.pixelSize: Theme.s(16)
                    }
                    Label {
                        anchors { left: input.left; right: tools.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                        elide: Text.ElideRight
                        visible: Search.mode !== "" && Search.term.length === 0
                        leftPadding: Theme.s(14)
                        text: ({ clipboard: "Clipboard · Ctrl+O view · Shift+Del remove", emoji: "Emoji", math: "Calculate", command: "Run a command", web: "Search the web", action: "Actions", app: "Apps only" })[Search.mode] ?? ""
                        color: Theme.textDim
                        font.pixelSize: Theme.s(16)
                    }

                    Row {
                        id: tools
                        anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                        spacing: Theme.s(2)
                        // Borrar todo el historial: pide un segundo clic (se rearma a los 3 s)
                        BarButton {
                            id: wipeBtn
                            property bool armed: false
                            visible: Search.mode === "clipboard"
                            implicitHeight: Theme.s(36); padding: Theme.s(10)
                            baseColor: armed ? Theme.error : "transparent"
                            tooltip: armed ? "Click again to delete the whole clipboard history" : "Clear clipboard history"
                            Icon { text: "delete_sweep"; size: Theme.s(20); color: wipeBtn.armed ? Theme.textOnError : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                            Label { visible: wipeBtn.armed; text: "Clear all?"; color: Theme.textOnError; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
                            onClicked: { if (armed) { armed = false; Search.clearClipboard(); } else { armed = true; disarm.restart(); } }
                            Timer { id: disarm; interval: 3000; onTriggered: wipeBtn.armed = false }
                            Connections { target: Search; function onOpenChanged() { wipeBtn.armed = false; } }
                        }
                        BarButton {
                            implicitWidth: Theme.s(36); implicitHeight: Theme.s(36)
                            Icon { text: "image_search"; color: Theme.textDim; size: Theme.s(20) }
                            tooltip: "Search a region of the screen (Google Lens)"
                            onClicked: { Search.open = false; RegionTools.search(); }
                        }
                        BarButton {
                            id: recognizeBtn
                            implicitWidth: Theme.s(36); implicitHeight: Theme.s(36)
                            baseColor: Toggles.recognizing ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18) : "transparent"
                            // Escuchando: dos ondas tipo sonar salen del centro mientras la nota late
                            Item {
                                parent: recognizeBtn   // fuera de la fila de contenido, centrado y debajo de la nota
                                anchors.fill: parent
                                z: -1
                                visible: Toggles.recognizing
                                Repeater {
                                    model: 2
                                    Rectangle {
                                        id: ring
                                        required property int index
                                        anchors.centerIn: parent
                                        width: Theme.s(24); height: width; radius: width / 2
                                        color: "transparent"; border.width: Theme.s(2); border.color: Theme.primary
                                        opacity: 0
                                        SequentialAnimation {
                                            running: Toggles.recognizing; loops: Animation.Infinite
                                            PauseAnimation { duration: ring.index * 900 }
                                            ParallelAnimation {
                                                NumberAnimation { target: ring; property: "scale"; from: 0.55; to: 1.35; duration: 1800; easing.type: Easing.OutCubic }
                                                NumberAnimation { target: ring; property: "opacity"; from: 0.7; to: 0; duration: 1800; easing.type: Easing.OutCubic }
                                            }
                                            PauseAnimation { duration: 900 - ring.index * 900 }
                                        }
                                    }
                                }
                            }
                            Icon {
                                id: noteIcon
                                text: "music_note"; color: Toggles.recognizing ? Theme.primary : Theme.textDim; size: Theme.s(20); fill: Toggles.recognizing
                                SequentialAnimation on scale {
                                    running: Toggles.recognizing; loops: Animation.Infinite
                                    onRunningChanged: if (!running) noteIcon.scale = 1
                                    NumberAnimation { to: 1.14; duration: 600; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
                                }
                            }
                            tooltip: Toggles.recognizing ? `Listening… stops on its own in ${Toggles.recognizeLeft} s · click to stop` : "Recognize the music playing"
                            onClicked: Toggles.toggleRecognize()
                        }
                    }
                }

                // ---------- workspaces (sin texto) ----------
                // Solo existe mientras la búsqueda está abierta: las vistas previas capturan las ventanas al crearse
                Loader {
                    // Sigue hasta que el launcher termina de irse (si no, desaparecía de golpe antes que la barra)
                    active: Search.open || content.opacity > 0
                    visible: Search.query.length === 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    sourceComponent: Overview {
                        screen: win.screen
                        onDone: Search.open = false
                    }
                }

                // ---------- resultados ----------
                Rectangle {
                    id: resultsCard
                    visible: Search.query.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: pill.width
                    height: Math.min(list.contentHeight, win.height * 0.6) + Theme.s(12)
                    radius: Theme.radiusCard
                    color: Theme.layer1
                    border.width: 1
                    border.color: Theme.line
                    clip: true
                    Behavior on height { Anim { duration: 200 } }

                    Label {
                        anchors.centerIn: parent
                        visible: list.count === 0
                        text: Search.mode === "clipboard" ? "Clipboard is empty" : "No results"
                        color: Theme.textDim
                    }

                    ListView {
                        id: list
                        anchors { fill: parent; margins: Theme.s(6) }
                        model: Search.results
                        boundsBehavior: Flickable.StopAtBounds
                        highlightMoveDuration: 140
                        highlightResizeDuration: 0
                        highlight: Rectangle { radius: Theme.radiusControl; color: Theme.layer3 }
                        // Posición del mouse en pantalla: el hover elige solo si el mouse se movió de verdad. Con las
                        // flechas la lista se desplaza bajo un cursor quieto, y Qt le da hover al de abajo
                        property var lastMouse
                        function mouseMoved(g) {
                            const moved = !!lastMouse && (lastMouse.x !== g.x || lastMouse.y !== g.y);
                            lastMouse = g;
                            return moved;
                        }
                        delegate: ResultItem {
                            width: list.width
                            current: ListView.isCurrentItem
                            onHovered: g => { if (list.mouseMoved(g)) list.currentIndex = index; }
                            onActivated: win.activate(index, false)
                            onViewRequested: win.viewImage(decoded)
                        }
                    }
                }
            }

            // Ver una imagen del portapapeles: se cierra el launcher y se abre el visor (no guarda nada)
            function viewImage(path) { Search.open = false; ImageViewer.show(path); }

            function activate(i, alt) {
                const r = Search.results[i];
                if (!r) return;
                if (alt && r.terminal) r.terminal(); else r.run();
                Search.open = false;
            }

            component ResultItem: Item {
                id: item
                required property var modelData
                required property int index
                property bool current: false
                signal hovered(point global)
                signal activated()
                signal viewRequested()
                readonly property bool isImage: modelData.kind === "clipboard" && modelData.clip.image
                property string decoded: ""          // ruta de la imagen ya decodificada (para el visor)
                height: isImage ? Theme.s(76) : Theme.s(52)

                Item {
                    id: iconBox
                    x: Theme.s(8)
                    anchors.verticalCenter: parent.verticalCenter
                    width: item.isImage ? Theme.s(88) : Theme.s(36)
                    height: item.isImage ? Theme.s(64) : Theme.s(36)

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusControl
                        visible: item.modelData.kind !== "app" && item.modelData.kind !== "emoji"
                        color: item.current ? Theme.primaryContainer : Theme.layer2
                        Behavior on color { ColorAnim { duration: 120 } }
                    }
                    AppIcon {
                        visible: item.modelData.kind === "app"
                        anchors.centerIn: parent
                        size: Theme.s(32)
                        source: item.modelData.entry ? Quickshell.iconPath(item.modelData.entry.icon, true) : ""
                    }
                    Text {
                        visible: item.modelData.kind === "emoji"
                        anchors.centerIn: parent
                        text: item.modelData.emoji ?? ""
                        font.pixelSize: Theme.s(26)
                    }
                    Icon {
                        visible: item.modelData.icon !== "" && !thumb.visible
                        anchors.centerIn: parent
                        text: item.modelData.icon
                        color: item.current ? Theme.textOnPrimaryContainer : Theme.textDim
                        size: Theme.s(20)
                    }
                    // Miniatura de una imagen del portapapeles (se decodifica una vez a /tmp)
                    ClippingRectangle {
                        id: thumb
                        anchors.fill: parent
                        radius: Theme.radiusControl
                        color: "transparent"
                        visible: item.isImage && img.status === Image.Ready
                        Image { id: img; anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.height: Theme.s(128) }
                    }
                    Process {
                        running: item.isImage
                        command: ["bash", "-c", "d=\"${XDG_RUNTIME_DIR:-/tmp}/shell-clipboard\"; mkdir -p \"$d\"; f=\"$d/$2.$3\"; [ -s \"$f\" ] || printf '%s' \"$1\" | cliphist decode > \"$f\"; echo \"$f\"",
                            "_", item.modelData.clip?.line ?? "", item.modelData.clip?.id ?? "", item.modelData.clip?.ext ?? ""]
                        stdout: StdioCollector { onStreamFinished: { item.decoded = text.trim(); img.source = "file://" + item.decoded; } }
                    }
                }

                Column {
                    anchors { left: iconBox.right; leftMargin: Theme.s(12); right: actionPill.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    spacing: Theme.s(1)
                    Label {
                        width: parent.width
                        text: item.modelData.name.replace(/\s+/g, " ")
                        color: Theme.textHi
                        font.pixelSize: Theme.s(14)
                        font.weight: item.modelData.kind === "math" ? Font.DemiBold : Font.Normal
                        maximumLineCount: 1
                    }
                    Label {
                        visible: text !== ""
                        width: parent.width
                        text: item.modelData.desc
                        color: Theme.textDim
                        font.pixelSize: Theme.s(12)
                    }
                }

                Rectangle {
                    id: actionPill
                    anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    width: actionRow.width + Theme.s(16); height: Theme.s(26)
                    radius: Theme.radiusSmall
                    color: item.current ? Theme.primary : "transparent"
                    opacity: item.current || mouse.containsMouse ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Row {
                        id: actionRow
                        anchors.centerIn: parent
                        spacing: Theme.s(4)
                        Label { text: item.modelData.action; color: item.current ? Theme.textOnPrimary : Theme.textDim; font.pixelSize: Theme.s(12); font.weight: Font.Medium }
                        Icon { text: "keyboard_return"; size: Theme.s(14); color: item.current ? Theme.textOnPrimary : Theme.textDim; visible: item.current }
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPositionChanged: m => item.hovered(mapToGlobal(m.x, m.y))
                    onClicked: item.activated()
                }
                // Imagen del portapapeles: abrirla en grande para verla
                BarButton {
                    id: viewBtn
                    visible: item.isImage && item.decoded !== "" && (item.current || mouse.containsMouse || viewBtn.hovered)
                    anchors { right: actionPill.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                    implicitHeight: Theme.s(26); padding: Theme.s(8)
                    baseColor: Theme.layer3
                    tooltip: "View (Ctrl+O)"
                    Icon { text: "open_in_full"; size: Theme.s(15); anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "View"; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                    onClicked: item.viewRequested()
                }
            }
        }
    }
}
