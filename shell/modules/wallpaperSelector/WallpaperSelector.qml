pragma ComponentBehavior: Bound
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings
import qs.modules.settings.widgets

// Selector de fondos (Super+Ctrl+T), arriba al centro bajo la barra. Mockup 11: mismo lenguaje que la
// ventana de Settings (barra de título con la ruta, riel con lugares y monitor, barra de estado).
// Teclado: flechas + Enter, escribir filtra, Alt+←/→/↑ historial y carpeta de arriba, Ctrl+L ruta,
// Ctrl+V va a la carpeta copiada, Esc cierra.
Scope {
    id: root
    FocusedScreen { id: fs; shown: GlobalState.wallpaperSelectorOpen; closeDelay: 250 }

    // Selector de archivos del sistema: vive fuera de la ventana, que se cierra antes de que se elija
    property string pickTarget: ""
    property string pickMode: ""
    function openPicker(dir, target, mode) {
        pickTarget = target; pickMode = mode;
        picker.command = ["zenity", "--file-selection", "--title=Choose wallpaper", "--filename=" + dir + "/",
            "--file-filter=Images and videos | *.jpg *.jpeg *.png *.webp *.bmp *.gif *.avif *.jxl *.mp4 *.webm *.mkv",
            "--file-filter=All files | *"];
        picker.running = true;
    }
    Process {
        id: picker
        stdout: StdioCollector {
            onStreamFinished: { const p = text.trim(); if (p) Wallpapers.set(p, root.pickTarget, root.pickMode, 0.3); }
        }
    }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            // Abierto y ya creado (para que las animaciones de entrada corran al crearse)
            property bool ready: false
            readonly property bool open: GlobalState.wallpaperSelectorOpen && ready
            screen: fs.screen
            anchors.top: true
            margins.top: Theme.s(Config.options.bar.height) + Theme.s(8)
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:wallpaperSelector"
            WlrLayershell.keyboardFocus: GlobalState.wallpaperSelectorOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            color: "transparent"
            implicitWidth: Theme.s(1080)
            implicitHeight: Theme.s(660)
            // Cerrándose no atrapa clics
            mask: GlobalState.wallpaperSelectorOpen ? null : noInput
            Region { id: noInput }

            HyprlandFocusGrab {
                windows: [win]
                active: GlobalState.wallpaperSelectorOpen
                onCleared: win.close()
            }

            property string dir: Wallpapers.directory   // se fija al abrir: navegar no cambia la carpeta por defecto
            property var history: []
            property var future: []
            property string filter: ""
            property string target: ""          // monitor al que va el fondo; "" = todos
            property bool dark: Toggles.darkMode    // modo con el que se aplica el fondo elegido
            property bool editingPath: false

            Component.onCompleted: {
                // Con fondos distintos por monitor arranca apuntando al enfocado; con el mismo, a todos
                const shown = Quickshell.screens.map(s => IiConfig.wallpaperFor(s.name));
                target = shown.some(p => p !== shown[0]) ? (Hyprland.focusedMonitor?.name ?? "") : "";
                ready = true;
                body.forceActiveFocus();
                loadThumbs();
            }
            onDirChanged: loadThumbs()

            function close() { GlobalState.wallpaperSelectorOpen = false; }
            function setDir(path) { dir = path.replace(/\/+$/, "") || "/"; filter = ""; }
            function go(path) {
                path = path.replace(/\/+$/, "") || "/";
                if (path === dir) return;
                history = [...history, dir]; future = [];
                setDir(path);
            }
            function goBack() { if (!history.length) return; future = [dir, ...future]; setDir(history[history.length - 1]); history = history.slice(0, -1); }
            function goForward() { if (!future.length) return; history = [...history, dir]; setDir(future[0]); future = future.slice(1); }
            function goUp() { if (dir !== "/") go(dir.slice(0, dir.lastIndexOf("/")) || "/"); }
            function modeFlag() { return dark !== Toggles.darkMode ? (dark ? "dark" : "light") : ""; }
            function apply(path) { Wallpapers.set(path, target, modeFlag(), 0.2); close(); }
            function activate(entry) { if (!entry) return; if (entry.dir) go(entry.path); else apply(entry.path); }
            function randomHere() {
                const files = entries.filter(e => !e.dir && !isCurrent(e.path));
                if (files.length) apply(files[Math.floor(Math.random() * files.length)].path);
            }
            function isCurrent(path) {
                return target ? IiConfig.wallpaperFor(target) === path : Quickshell.screens.some(s => IiConfig.wallpaperFor(s.name) === path);
            }
            // URI escapada como GLib (encodeURI deja ? y # sin escapar): su md5 es el nombre de la miniatura
            function fileUrl(path) { return "file://" + encodeURI(path).replace(/\?/g, "%3F").replace(/#/g, "%23"); }
            function thumb(path) { return "file://" + Paths.cache + "/thumbnails/large/" + Qt.md5(fileUrl(path)) + ".png"; }
            function editPath() {
                editingPath = true;
                pathBox.text = dir === Paths.home || dir.startsWith(Paths.home + "/") ? "~" + dir.slice(Paths.home.length) : dir;
                pathBox.input.forceActiveFocus();
                pathBox.input.selectAll();
            }
            function endEditPath() { editingPath = false; body.forceActiveFocus(); }

            // Miniaturas: solo se cargan las que existen en el caché; las que faltan las hace thumbs.py y
            // avisa de cada una al terminarla. Si no pudo, se usa la imagen reducida.
            property var thumbReady: ({})
            property int thumbRev: 0
            property bool thumbsDone: false
            function loadThumbs() {
                thumbs.running = false;
                thumbReady = {}; thumbRev++; thumbsDone = false;
                thumbs.command = [Paths.scripts + "/wallpapers/thumbs.py", dir];
                thumbs.running = true;
            }
            Process {
                id: thumbs
                stdout: SplitParser { onRead: line => { win.thumbReady[line] = true; win.thumbRev++; } }
                onExited: win.thumbsDone = true
            }

            FolderListModel {
                id: folder
                folder: win.fileUrl(win.dir)
                nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.bmp", "*.gif", "*.avif", "*.jxl", "*.mp4", "*.webm", "*.mkv"]
                caseSensitive: false
                showDirsFirst: true
                showDotAndDotDot: false
                sortField: FolderListModel.Name
            }
            readonly property int total: folder.count
            readonly property var entries: {
                folder.status;
                const n = folder.count, q = filter.toLowerCase(), out = [];
                for (let i = 0; i < n; i++) {
                    const name = folder.get(i, "fileName");
                    if (q && !name.toLowerCase().includes(q)) continue;
                    out.push({ name, path: folder.get(i, "filePath"), dir: folder.get(i, "fileIsDir") });
                }
                return out;
            }
            // El fondo marcado (teclado o mouse) se deja preparado para que aplicarlo sea inmediato:
            // miniatura para matugen y tipo de esquema, cacheados por imagen (shellctl colors --prewarm)
            Timer {
                id: prewarm
                interval: 250
                onTriggered: {
                    const e = win.entries[grid.currentIndex];
                    if (e && !e.dir && !/\.(mp4|webm|mkv)$/i.test(e.name)) Quickshell.execDetached([Paths.shellctl, "colors", "--prewarm", e.path]);
                }
            }
            Connections { target: grid; function onCurrentIndexChanged() { prewarm.restart(); } }
            // Al cargar la carpeta queda marcado el fondo actual
            onEntriesChanged: {
                const i = filter ? 0 : Math.max(0, entries.findIndex(e => isCurrent(e.path)));
                grid.currentIndex = i;
                grid.positionViewAtIndex(i, GridView.Contain);
            }

            // Carpetas del usuario (~/.config/user-dirs.dirs, puede estar en otro idioma)
            FileView { id: userDirs; path: Paths.home + "/.config/user-dirs.dirs" }
            function userDir(key, fallback) {
                const m = (userDirs.loaded ? userDirs.text() : "").match(new RegExp("^XDG_" + key + '_DIR="(.*)"', "m"));
                return m ? m[1].replace("$HOME", Paths.home) : Paths.home + "/" + fallback;
            }
            readonly property var places: [
                { icon: "home", title: "Home", path: Paths.home },
                { icon: "description", title: "Documents", path: userDir("DOCUMENTS", "Documents") },
                { icon: "download", title: "Downloads", path: userDir("DOWNLOAD", "Downloads") },
                { icon: "image", title: "Pictures", path: userDir("PICTURES", "Pictures") },
                { icon: "movie", title: "Videos", path: userDir("VIDEOS", "Videos") },
                { icon: "wallpaper", title: "Wallpapers", path: Config.options.background.wallpaperDir || userDir("PICTURES", "Pictures") + "/Wallpapers" }
            ]
            readonly property var crumbs: {
                const inHome = dir === Paths.home || dir.startsWith(Paths.home + "/");
                const out = [inHome ? { label: "~", path: Paths.home } : { label: "/", path: "/" }];
                let acc = inHome ? Paths.home : "";
                for (const part of (inHome ? dir.slice(Paths.home.length) : dir).split("/").filter(p => p)) {
                    acc += "/" + part;
                    out.push({ label: part, path: acc });
                }
                return out;
            }

            // Ctrl+V: ruta o archivo copiado (texto o file://) → esa carpeta (con un archivo, filtrada a él)
            Process {
                id: paste
                command: ["bash", "-c", 'p=$(wl-paste -n 2>/dev/null | head -n1); p=${p#file://}; p=$(printf "%b" "${p//%/\\\\x}"); if [ -d "$p" ]; then echo "d$p"; elif [ -f "$p" ]; then echo "f$p"; fi']
                stdout: StdioCollector {
                    onStreamFinished: {
                        const t = text.trim();
                        if (t[0] === "d") win.go(t.slice(1));
                        else if (t[0] === "f") {
                            const p = t.slice(1), cut = p.lastIndexOf("/");
                            win.go(p.slice(0, cut) || "/");
                            win.filter = p.slice(cut + 1);
                        }
                    }
                }
            }

            // Teclas comunes al panel y al buscador; true si la tomó
            function nav(e) {
                const alt = e.modifiers & Qt.AltModifier;
                const cols = grid.columns, n = entries.length;
                const move = d => { if (n) { grid.currentIndex = Math.max(0, Math.min(n - 1, grid.currentIndex + d)); grid.positionViewAtIndex(grid.currentIndex, GridView.Contain); } };
                if (e.key === Qt.Key_Escape) { if (filter) { filter = ""; body.forceActiveFocus(); } else close(); }
                else if (alt && e.key === Qt.Key_Left) goBack();
                else if (alt && e.key === Qt.Key_Right) goForward();
                else if (alt && e.key === Qt.Key_Up) goUp();
                else if (e.key === Qt.Key_Left) move(-1);
                else if (e.key === Qt.Key_Right) move(1);
                else if (e.key === Qt.Key_Up) move(-cols);
                else if (e.key === Qt.Key_Down) move(cols);
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) activate(entries[grid.currentIndex]);
                else return false;
                return true;
            }

            ClippingRectangle {
                id: card
                width: parent.width
                height: parent.height
                radius: Theme.radiusWindow
                color: Theme.bg
                border.width: 1
                border.color: Theme.line
                opacity: win.open ? 1 : 0
                y: win.open || Theme.reduceMotion ? 0 : -Theme.s(12)
                Behavior on opacity { NumberAnimation { duration: win.open ? 180 : 140 } }
                Behavior on y { Anim { duration: 300 } }

                // Botones atrás/adelante del mouse
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.BackButton | Qt.ForwardButton
                    onPressed: m => m.button === Qt.BackButton ? win.goBack() : win.goForward()
                }

                Item {
                    id: body
                    anchors.fill: parent
                    focus: true
                    Keys.onPressed: e => {
                        const ctrl = e.modifiers & Qt.ControlModifier;
                        // Esc o Backspace que suben desde la ruta que se está escribiendo
                        if (win.editingPath && (e.key === Qt.Key_Escape || e.key === Qt.Key_Backspace)) { if (e.key === Qt.Key_Escape) win.endEditPath(); }
                        else if (win.nav(e)) {}
                        else if (ctrl && e.key === Qt.Key_L) win.editPath();
                        else if (ctrl && e.key === Qt.Key_V) paste.running = true;
                        else if (e.key === Qt.Key_Backspace) win.goUp();
                        else if (e.key === Qt.Key_Slash) searchInput.forceActiveFocus();
                        else if (!ctrl && !(e.modifiers & Qt.AltModifier) && e.text.length && e.text >= " ") {
                            win.filter += e.text;
                            searchInput.forceActiveFocus();
                            searchInput.cursorPosition = searchInput.text.length;
                        } else return;
                        e.accepted = true;
                    }

                    // ---------- barra de título: nombre, historial, ruta, buscador, cerrar ----------
                    Item {
                        id: titleBar
                        width: parent.width; height: Theme.s(46)

                        Row {
                            id: titleRow
                            x: Theme.s(18); anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.s(10)
                            Icon { text: "wallpaper"; color: Theme.primary; size: Theme.s(20); anchors.verticalCenter: parent.verticalCenter }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: "Wallpaper"; color: Theme.textHi; font.pixelSize: Theme.s(14.5); font.weight: Font.DemiBold }
                        }
                        Row {
                            id: navButtons
                            anchors { left: titleRow.right; leftMargin: Theme.s(14); verticalCenter: parent.verticalCenter }
                            spacing: Theme.s(2)
                            Repeater {
                                model: [
                                    { icon: "arrow_back", tip: "Back  (Alt+←)", on: win.history.length > 0, act: () => win.goBack() },
                                    { icon: "arrow_forward", tip: "Forward  (Alt+→)", on: win.future.length > 0, act: () => win.goForward() },
                                    { icon: "arrow_upward", tip: "Up  (Alt+↑)", on: win.dir !== "/", act: () => win.goUp() }
                                ]
                                delegate: BarButton {
                                    id: navBtn
                                    required property var modelData
                                    implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
                                    tooltip: modelData.tip
                                    opacity: modelData.on ? 1 : 0.4
                                    Icon { text: navBtn.modelData.icon; color: Theme.textDim; size: Theme.s(18) }
                                    onClicked: if (modelData.on) modelData.act()
                                }
                            }
                        }

                        // Ruta: migas clicables; Ctrl+L o doble clic para escribirla
                        Item {
                            id: crumbArea
                            anchors { left: navButtons.right; leftMargin: Theme.s(4); right: searchBox.left; rightMargin: Theme.s(8); top: parent.top; bottom: parent.bottom }
                            clip: true
                            visible: !win.editingPath
                            MouseArea { anchors.fill: parent; onDoubleClicked: win.editPath() }
                            Row {
                                // Si no entra, se ve el final (la carpeta actual)
                                x: Math.min(0, crumbArea.width - width)
                                anchors.verticalCenter: parent.verticalCenter
                                Repeater {
                                    model: win.crumbs
                                    delegate: Row {
                                        id: crumb
                                        required property var modelData
                                        required property int index
                                        readonly property bool last: index === win.crumbs.length - 1
                                        anchors.verticalCenter: parent.verticalCenter
                                        // "/" entre partes (después de la raíz "/" no hace falta otra)
                                        Label {
                                            visible: crumb.index > 0 && !(crumb.index === 1 && win.crumbs[0].label === "/")
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "/"; color: Theme.textDim; opacity: 0.6
                                            font.pixelSize: Theme.s(13.5)
                                        }
                                        BarButton {
                                            implicitHeight: Theme.s(28); padding: Theme.s(8)
                                            Label {
                                                text: crumb.modelData.label
                                                color: crumb.last ? Theme.textHi : Theme.textDim
                                                font.pixelSize: Theme.s(13.5)
                                                font.weight: crumb.last ? Font.DemiBold : Font.Normal
                                            }
                                            onClicked: win.go(crumb.modelData.path)
                                        }
                                    }
                                }
                            }
                        }
                        TextBox {
                            id: pathBox
                            visible: win.editingPath
                            implicitHeight: Theme.s(30)
                            anchors { left: navButtons.right; leftMargin: Theme.s(6); right: searchBox.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                            onAccepted: { win.go(text.trim().replace(/^~/, Paths.home)); win.endEditPath(); }
                            Connections {
                                target: pathBox.input
                                function onActiveFocusChanged() { if (!pathBox.input.activeFocus && win.editingPath) win.editingPath = false; }
                            }
                        }

                        Rectangle {
                            id: searchBox
                            anchors { right: closeButton.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                            width: Theme.s(230); height: Theme.s(30)
                            radius: Theme.radiusControl
                            color: Theme.layer2
                            border.width: 1
                            border.color: searchInput.activeFocus ? Theme.primary : Theme.line
                            Behavior on border.color { ColorAnim {} }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: searchInput.forceActiveFocus() }
                            Icon { id: searchIcon; x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter; text: "search"; color: Theme.textDim; size: Theme.s(16) }
                            TextInput {
                                id: searchInput
                                anchors { left: searchIcon.right; leftMargin: Theme.s(7); right: slashKey.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                                color: Theme.text
                                selectionColor: Theme.primaryContainer
                                selectedTextColor: Theme.onPrimaryContainer
                                font.family: Theme.font
                                font.pixelSize: Theme.s(12.5)
                                clip: true
                                text: win.filter
                                onTextEdited: win.filter = text
                                Keys.onPressed: e => {
                                    if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) return;   // mueven el cursor
                                    // Backspace con el buscador vacío no sube de carpeta
                                    if (win.nav(e) || (e.key === Qt.Key_Backspace && !text)) e.accepted = true;
                                }
                            }
                            Label {
                                anchors.fill: searchInput
                                visible: searchInput.text === ""
                                text: "Search"
                                color: Theme.textDim
                                font.pixelSize: Theme.s(12.5)
                            }
                            Kbd { id: slashKey; anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter } text: "/"; opacity: searchInput.text === "" ? 1 : 0 }
                        }
                        WinButton {
                            id: closeButton
                            anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                            icon: "close"; danger: true; tooltip: "Close  (Esc)"
                            onClicked: win.close()
                        }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line }
                    }

                    // ---------- riel: lugares, monitor de destino y modo ----------
                    Rectangle {
                        id: rail
                        anchors { top: titleBar.bottom; bottom: statusBar.top; left: parent.left }
                        width: Theme.s(210)
                        color: Theme.layer1
                        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.line }

                        Column {
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.s(10) }
                            spacing: Theme.s(2)

                            GroupTitle { text: "PLACES"; topPadding: Theme.s(4) }
                            Repeater {
                                model: win.places
                                delegate: NavCard {
                                    required property var modelData
                                    info: modelData
                                    railMode: true
                                    width: parent.width; height: Theme.s(34)
                                    selected: win.dir === modelData.path
                                    onClicked: win.go(modelData.path)
                                }
                            }

                            // Con varios monitores: a cuál va el fondo elegido
                            GroupTitle { text: "APPLY TO"; visible: Quickshell.screens.length > 1 }
                            Repeater {
                                model: Quickshell.screens.length > 1
                                    ? [{ output: "", icon: "select_all", title: "All monitors" }]
                                        .concat(Quickshell.screens.map(s => ({ output: s.name, icon: "monitor", title: s.model || s.name })))
                                    : []
                                delegate: NavCard {
                                    required property var modelData
                                    info: modelData
                                    railMode: true
                                    width: parent.width; height: Theme.s(34)
                                    selected: win.target === modelData.output
                                    onClicked: win.target = modelData.output
                                }
                            }
                        }

                        // Modo con el que se aplica el fondo
                        Item {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: Theme.s(78)
                            Rectangle { width: parent.width; height: 1; color: Theme.line }
                            GroupTitle { x: Theme.s(2); y: 0; text: "MODE" }
                            Segmented {
                                x: Theme.s(12); y: Theme.s(36)
                                width: parent.width - Theme.s(24)
                                fill: true
                                options: [{ value: false, label: "Light", icon: "light_mode" }, { value: true, label: "Dark", icon: "dark_mode" }]
                                value: win.dark
                                onPicked: v => win.dark = v
                            }
                        }
                    }

                    // ---------- miniaturas ----------
                    GridView {
                        id: grid
                        readonly property int columns: 4
                        anchors { left: rail.right; right: parent.right; top: titleBar.bottom; bottom: statusBar.top; leftMargin: Theme.s(16); rightMargin: Theme.s(2) }
                        cellWidth: Math.floor(width / columns)
                        cellHeight: Math.round((cellWidth - Theme.s(12)) * 9 / 16) + Theme.s(36)
                        topMargin: Theme.s(14); bottomMargin: Theme.s(8)
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        cacheBuffer: cellHeight * 2
                        model: win.entries
                        currentIndex: 0

                        delegate: Item {
                            id: cell
                            required property var modelData
                            required property int index
                            width: grid.cellWidth
                            height: grid.cellHeight
                            readonly property bool selected: grid.currentIndex === index
                            readonly property bool current: !modelData.dir && win.isCurrent(modelData.path)
                            readonly property bool video: /\.(mp4|webm|mkv)$/i.test(modelData.name)
                            readonly property bool hasThumb: win.thumbRev >= 0 && win.thumbReady[modelData.path] === true

                            ClippingRectangle {
                                id: frame
                                width: parent.width - Theme.s(12)
                                height: Math.round(width * 9 / 16)
                                radius: Theme.radiusCard
                                color: Theme.layer2
                                border.width: cell.selected ? 2 : 1
                                border.color: cell.selected ? Theme.primary : ma.containsMouse ? Theme.outlineDim : Theme.line
                                Behavior on border.color { ColorAnim { duration: 150 } }

                                Image {
                                    id: img
                                    anchors.fill: parent
                                    visible: !cell.modelData.dir
                                    asynchronous: true
                                    fillMode: Image.PreserveAspectCrop
                                    // Miniatura del caché; si thumbs.py no pudo hacerla, la imagen reducida
                                    readonly property bool fallback: !cell.hasThumb && win.thumbsDone && !cell.video
                                    sourceSize.width: fallback ? Math.round(width) : 0
                                    source: cell.modelData.dir ? "" : cell.hasThumb ? win.thumb(cell.modelData.path)
                                        : fallback ? win.fileUrl(cell.modelData.path) : ""
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 150 } }
                                }
                                Icon {
                                    anchors.centerIn: parent
                                    visible: cell.modelData.dir || img.status !== Image.Ready
                                    text: cell.modelData.dir ? "folder" : cell.video ? "movie" : "image"
                                    fill: cell.modelData.dir
                                    size: Theme.s(cell.modelData.dir ? 40 : 26)
                                    color: cell.modelData.dir ? Theme.primary : Theme.outlineDim
                                }
                                Rectangle {
                                    visible: cell.current
                                    x: Theme.s(7); y: Theme.s(7)
                                    width: badge.implicitWidth + Theme.s(12); height: Theme.s(20)
                                    radius: Theme.radiusSmall
                                    color: Theme.primaryContainer
                                    Row {
                                        id: badge
                                        anchors.centerIn: parent
                                        spacing: Theme.s(4)
                                        Icon { text: "check_circle"; fill: true; size: Theme.s(14); color: Theme.onPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                                        Label { text: "Current"; color: Theme.onPrimaryContainer; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                                    }
                                }
                            }
                            Label {
                                anchors { left: frame.left; right: frame.right; top: frame.bottom; topMargin: Theme.s(6); leftMargin: Theme.s(2); rightMargin: Theme.s(2) }
                                text: cell.modelData.name
                                color: cell.current ? Theme.primary : cell.selected ? Theme.textHi : Theme.textDim
                                font.pixelSize: Theme.s(12)
                            }
                            MouseArea {
                                id: ma
                                anchors { fill: parent; rightMargin: Theme.s(12) }
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: grid.currentIndex = cell.index
                                onClicked: win.activate(cell.modelData)
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: grid
                        spacing: Theme.s(8)
                        visible: win.entries.length === 0 && folder.status === FolderListModel.Ready
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; text: win.filter ? "search_off" : "hide_image"; size: Theme.s(32); color: Theme.outlineDim }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: win.filter ? "Nothing matches “" + win.filter + "”" : "No images in this folder"
                            color: Theme.textDim
                        }
                    }

                    // ---------- barra de estado ----------
                    Rectangle {
                        id: statusBar
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: Theme.s(34)
                        color: Theme.layer1
                        Rectangle { width: parent.width; height: 1; color: Theme.line }

                        Label {
                            x: Theme.s(16); anchors.verticalCenter: parent.verticalCenter
                            text: win.filter ? win.entries.length + " of " + win.total + " items" : win.total + (win.total === 1 ? " item" : " items")
                            color: Theme.textDim
                            font.pixelSize: Theme.s(12)
                        }
                        Row {
                            anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                            spacing: Theme.s(14)
                            Repeater {
                                model: [["↵", "Apply"], ["Alt ←→", "History"], ["Ctrl L", "Path"], ["Esc", "Close"]]
                                delegate: Row {
                                    id: hint
                                    required property var modelData
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Theme.s(6)
                                    Kbd { text: hint.modelData[0]; anchors.verticalCenter: parent.verticalCenter }
                                    Label { text: hint.modelData[1]; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                                }
                            }
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.s(6)
                                ActionButton { icon: "shuffle"; text: "Shuffle"; implicitHeight: Theme.s(26); tooltip: "Random from this folder"; onClicked: win.randomHere() }
                                ActionButton {
                                    icon: "open_in_new"; text: "Open file…"; implicitHeight: Theme.s(26)
                                    onClicked: { root.openPicker(win.dir, win.target, win.modeFlag()); win.close(); }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component GroupTitle: Label {
        leftPadding: Theme.s(12); topPadding: Theme.s(12); bottomPadding: Theme.s(6)
        color: Theme.textDim
        font.pixelSize: Theme.s(10.5)
        font.weight: Font.DemiBold
        font.letterSpacing: Theme.s(0.8)
    }
    component Kbd: Rectangle {
        property alias text: kbdLabel.text
        width: kbdLabel.implicitWidth + Theme.s(12); height: Theme.s(19)
        radius: Theme.s(4)
        color: Theme.layer3
        border.width: 1; border.color: Theme.line
        Label { id: kbdLabel; anchors.centerIn: parent; color: Theme.textDim; font.family: Theme.fontMono; font.pixelSize: Theme.s(10.5); font.weight: Font.Medium }
    }
}
