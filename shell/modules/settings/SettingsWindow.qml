pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.pages

// Settings (Super+I, botón del sidebar, `ipc call settings open <página>`), como el mockup 08 "Desktop".
// Inicio: fondo y monitores arriba, buscador y todas las secciones en grilla. Al abrir una, las tarjetas
// vuelan a la izquierda y forman el riel; a la derecha de la página, "On this page". Ctrl+F busca.
Scope {
    id: root

    LazyLoader {
        active: GlobalState.settingsOpen

        FloatingWindow {
            id: win
            title: "Shell Settings"
            // Grande y centrada; las reglas de Hyprland (Shortcuts.qml) la hacen flotar
            implicitWidth: Math.round((Screens.main?.width ?? 2560) * 0.62)
            implicitHeight: Math.round((Screens.main?.height ?? 1440) * 0.8)
            minimumSize: Qt.size(Theme.s(900), Theme.s(600))
            visible: true
            color: Theme.bg
            // Cerrada desde Hyprland (Super+Q) o con Esc
            onClosed: GlobalState.settingsOpen = false

            property string page: GlobalState.settingsPage
            readonly property bool home: page === ""
            // Sub-páginas (como una web: se entra y se vuelve): "sound/sounds", "notifications/app/<clave>".
            // El riel marca la página de arriba; atrás (crumb, Alt+←, botón atrás del mouse) vuelve a ella
            readonly property var parts: page.split("/")
            readonly property string topKey: parts[0]
            readonly property string viewKey: parts.slice(0, 2).join("/")
            readonly property string pageArg: parts.slice(2).join("/")
            // Historial como un navegador: atrás (botón de la barra de título, Alt+←, botón atrás del mouse) vuelve a lo
            // que se vio antes, también al inicio. Sin historial (abierta directo en una página) sube un nivel.
            property var history: []
            readonly property bool canGoBack: history.length > 0 || !home
            function go(to) {
                if (to === page) return;
                history = [...history, page].slice(-50);
                page = to;
            }
            function up() { page = parts.length > 1 ? topKey : ""; }
            function back() {
                if (history.length === 0) { up(); return; }
                const h = [...history];
                page = h.pop();
                history = h;
            }
            Connections {
                target: GlobalState
                function onSettingsPageChanged() { win.history = []; win.page = GlobalState.settingsPage; }
                function onSettingsRaise() { win.history = []; win.page = GlobalState.settingsPage; raiseLater.start(); }
                function onSettingsNavigate(page) { win.go(page); }
            }
            // Si ya estaba abierta en otro workspace o monitor, la trae al actual (como en end-4)
            function raise() { ShellWindows.raise(win.title); }
            Timer { id: raiseLater; interval: 200; onTriggered: win.raise() }
            Component.onCompleted: raiseLater.start()

            readonly property var groups: [
                { title: "System", pages: [
                    { key: "quick", icon: "bolt", title: "Quick", sub: "Toggles and power profile" },
                    { key: "display", icon: "desktop_windows", title: "Display", sub: "Monitors, layout and resolution" },
                    { key: "network", icon: "wifi", title: "Network", sub: "Wi-Fi, Ethernet and VPN" },
                    { key: "bluetooth", icon: "bluetooth", title: "Bluetooth", sub: "Devices and pairing" },
                    { key: "sound", icon: "volume_up", title: "Sound", sub: "Output, input and apps" },
                    { key: "notifications", icon: "notifications", title: "Notifications", sub: "Popups, Do not disturb and each app" },
                    { key: "camera", icon: "videocam", title: "Camera", sub: "Test it, turn it off and see who uses it" },
                    { key: "apps", icon: "apps", title: "Default apps", sub: "What opens each file and link" },
                    { key: "lighting", icon: "lightbulb", title: "Lighting", sub: "Fans, cooler screen, board and memory RGB" } ] },
                { title: "Look & feel", pages: [
                    { key: "appearance", icon: "palette", title: "Appearance", sub: "Size, mode, shape and type" },
                    { key: "themes", icon: "format_paint", title: "Themes", sub: "Wallpaper colors or a fixed theme" },
                    { key: "bar", icon: "toolbar", title: "Bar", sub: "Modules and layout" },
                    { key: "animations", icon: "animation", title: "Animations", sub: "Windows and workspaces" },
                    { key: "background", icon: "wallpaper", title: "Background", sub: "Wallpaper and desktop clock" } ] },
                { title: "Desktop", pages: [
                    { key: "keybinds", icon: "keyboard", title: "Keybinds", sub: "Keyboard layout and every shortcut" },
                    { key: "interface", icon: "dashboard", title: "Interface", sub: "Search and on-screen display" },
                    { key: "calendar", icon: "calendar_month", title: "Calendar", sub: "Accounts, reminders, holidays" },
                    { key: "lock", icon: "lock", title: "Lock & login", sub: "Fingerprint and keyring" },
                    { key: "services", icon: "apps", title: "Services", sub: "Weather, translation and Claude accounts" } ] },
                { title: "Maintenance", pages: [
                    { key: "monitor", icon: "monitoring", title: "System monitor", sub: "Live CPU, memory, GPU, disks and network" },
                    { key: "performance", icon: "speed", title: "Performance", sub: "Kernel, CPU and services" },
                    { key: "disks", icon: "hard_drive", title: "Disks", sub: "Health and cleanup" },
                    { key: "update", icon: "update", title: "Update", sub: "System and dotfiles" },
                    { key: "about", icon: "info", title: "About", sub: "Version and credits" } ] }
            ]
            readonly property var pages: groups.reduce((acc, g, gi) => acc.concat(g.pages.map(p => Object.assign({ group: gi }, p))), [])
            readonly property var current: pages.find(p => p.key === topKey) ?? null

            // ---------- atajos ----------
            Shortcut { sequence: "Ctrl+F"; onActivated: search.open() }
            Shortcut { sequence: "Escape"; onActivated: { if (GlobalState.settingsModal) GlobalState.settingsModal.close(); else if (search.active) search.close(); else if (!win.home) win.up(); else GlobalState.settingsOpen = false; } }
            Shortcut { sequence: "Alt+Left"; onActivated: if (win.canGoBack) win.back() }
            TapHandler { acceptedButtons: Qt.BackButton; onTapped: if (win.canGoBack) win.back() }
            Shortcut { sequence: "Ctrl+W"; onActivated: GlobalState.settingsOpen = false }

            // ---------- barra de título ----------
            Item {
                id: titleBar
                z: 5
                width: parent.width; height: Theme.s(46)
                WindowDragArea {}
                Row {
                    x: Theme.s(10); anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.s(10)
                    WinButton { icon: "arrow_back"; tooltip: "Back (Alt+←)"; enabled: win.canGoBack; opacity: enabled ? 1 : 0.35
                        anchors.verticalCenter: parent.verticalCenter; onClicked: win.back() }
                    Icon { text: "tune"; color: Theme.primary; size: Theme.s(20); anchors.verticalCenter: parent.verticalCenter }
                    Label { anchors.verticalCenter: parent.verticalCenter; text: "Settings"; color: Theme.textHi; font.pixelSize: Theme.s(14.5); font.weight: Font.DemiBold }
                    Label { anchors.verticalCenter: parent.verticalCenter; visible: !win.home; text: "/  " + (win.current?.title ?? "") + (pageLoader.item?.parentKey ? "  /  " + pageLoader.item.title : ""); color: Theme.textDim; font.pixelSize: Theme.s(14) }
                }
                Row {
                    anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    spacing: Theme.s(4)
                    WinButton { icon: "remove"; tooltip: "Minimize"; onClicked: ShellWindows.minimize(win.title) }
                    WinButton { icon: "crop_square"; tooltip: "Maximize"; onClicked: ShellWindows.toggleMaximized(win.title) }
                    WinButton { icon: "close"; danger: true; onClicked: GlobalState.settingsOpen = false }
                }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line; opacity: win.home ? 0 : 1 }
            }

            Item {
                id: body
                anchors { top: titleBar.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }

                readonly property int cols: width > Theme.s(820) ? 4 : 3
                readonly property real gap: Theme.s(8)
                readonly property real railW: Theme.s(236)
                readonly property real itemH: Theme.s(36)
                readonly property real headH: Theme.s(30)
                readonly property real railTop: Theme.s(58)                    // debajo del buscador
                readonly property real groupsTop: railTop + itemH + Theme.s(4)   // debajo de "Home"
                readonly property real searchHomeY: Theme.s(24) + hero.height + Theme.s(20)
                readonly property real gridTop: searchHomeY + Theme.s(36) + Theme.s(6)
                readonly property real homePad: Theme.s(40)
                readonly property real cardW: (width - homePad * 2 - gap * (cols - 1)) / cols
                readonly property real cardH: Theme.s(62)
                readonly property real homeHeadH: Theme.s(36)                    // título de grupo en el inicio
                // Inicio: cada grupo es un título y sus tarjetas, en filas de `cols`
                function homeGroupY(gi) { return gridTop + win.groups.slice(0, gi).reduce((acc, g) => acc + homeHeadH + Math.ceil(g.pages.length / cols) * (cardH + gap), 0); }
                readonly property bool showToc: !win.home && width > Theme.s(1150)
                HoverHandler { id: bodyHover }
                function groupY(gi) { return groupsTop + win.groups.slice(0, gi).reduce((acc, g) => acc + headH + g.pages.length * itemH, 0); }

                // Fondo del riel
                Rectangle {
                    x: win.home ? -width : 0
                    width: body.railW; height: parent.height
                    color: Theme.layer1
                    Behavior on x { Anim { duration: 380 } }
                    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.line }

                    // Quién: usuario, máquina y tiempo encendida
                    Rectangle { anchors { left: parent.left; right: parent.right; bottom: ident.top } height: 1; color: Theme.line }
                    Item {
                        id: ident
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: Theme.s(62)
                        Avatar {
                            id: avatar
                            x: Theme.s(16); anchors.verticalCenter: parent.verticalCenter
                            width: Theme.s(34); height: width
                            Rectangle {
                                anchors.fill: parent; radius: Theme.s(9)
                                color: Theme.primaryContainer
                                Label { anchors.centerIn: parent; text: (Quickshell.env("USER") || "?")[0].toUpperCase(); color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold }
                            }
                        }
                        // Lápiz al pasar el mouse; clic = cambiarla (mockup 19). Afuera de Avatar: lo de adentro se oculta con foto
                        Rectangle {
                            x: avatar.x + avatar.width - width / 2 - Theme.s(2); y: avatar.y + avatar.height - height / 2 - Theme.s(2)
                            width: Theme.s(18); height: width; radius: width / 2
                            visible: avatarHover.hovered
                            color: Theme.layer4; border.width: 1; border.color: Theme.line
                            Icon { anchors.centerIn: parent; text: "edit"; size: Theme.s(12); color: Theme.textHi }
                        }
                        Item {
                            x: avatar.x; y: avatar.y; width: avatar.width; height: avatar.height
                            HoverHandler { id: avatarHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { win.go("lock"); reveal.label = "Your picture"; reveal.section = ""; reveal.restart(); } }
                        }
                        Column {
                            anchors { left: avatar.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                            Label { text: Quickshell.env("USER") || ""; color: Theme.textHi; font.weight: Font.DemiBold; font.pixelSize: Theme.s(13) }
                            Label { text: hostname.name + " · " + Uptime.text; color: Theme.textDim; font.pixelSize: Theme.s(11.5) }
                        }
                        HostName { id: hostname }
                    }
                }

                // ---------- tarjetas / riel ----------
                // Las mismas piezas: en inicio son una grilla y al abrir una página se deslizan (escalonadas)
                // a su lugar en el riel.
                Flickable {
                    id: navFlick
                    anchors { top: parent.top; left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: win.home ? 0 : Theme.s(62) }
                    contentHeight: win.home ? body.homeGroupY(win.groups.length) + Theme.s(24)
                        : body.groupY(win.groups.length) + Theme.s(12)
                    // Con una página abierta el riel solo se mueve con el mouse encima: si no, la rueda que la página
                    // deja pasar en su tope o su final (y la que cae sobre "On this page") lo desplazaba
                    interactive: win.home || bodyHover.point.position.x < body.railW
                    clip: true
                    maximumFlickVelocity: Theme.s(3500)

                    // Al abrir una página el riel se desplaza lo justo para que se vea la elegida (si no, queda con el
                    // desplazamiento de la grilla del inicio y las de abajo, como About, quedan fuera de la vista)
                    function revealCurrent() {
                        if (win.home || !win.current) return;
                        const idx = win.groups[win.current.group].pages.findIndex(p => p.key === win.current.key);
                        const top = body.groupY(win.current.group) + body.headH + idx * body.itemH;
                        const maxY = Math.max(0, contentHeight - height);
                        let y = Math.min(contentY, maxY);
                        // Si es la primera de su grupo, que se vea también el título (y "Home", en el primer grupo)
                        const above = idx > 0 ? 0 : body.headH + (win.current.group === 0 ? body.groupsTop - body.railTop : 0);
                        // Arriba lo tapa el buscador; abajo, un poco de aire
                        if (top - above < y + body.railTop) y = top - above - body.railTop;
                        else if (top + body.itemH > y + height - Theme.s(8)) y = top + body.itemH - height + Theme.s(8);
                        railScroll.to = Math.max(0, Math.min(maxY, y));
                        railScroll.restart();
                    }
                    Anim { id: railScroll; target: navFlick; property: "contentY"; duration: 420 }
                    Connections {
                        target: win
                        function onTopKeyChanged() { Qt.callLater(navFlick.revealCurrent); }
                        function onHomeChanged() { Qt.callLater(navFlick.revealCurrent); }
                    }
                    Component.onCompleted: Qt.callLater(revealCurrent)

                    // ---------- inicio: pantallas + colores ----------
                    HomeHero {
                        id: hero
                        x: body.homePad
                        y: Theme.s(24) + (win.home ? 0 : -Theme.s(30))
                        width: body.width - body.homePad * 2
                        height: implicitHeight
                        opacity: win.home ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 220 } }
                        Behavior on y { Anim { duration: 380 } }
                        onOpenPage: key => win.go(key)
                    }

                    // "Home" arriba del riel
                    NavCard {
                        info: ({ icon: "home", title: "Home" })
                        railMode: true
                        x: Theme.s(10); y: body.railTop
                        width: body.railW - Theme.s(20); height: body.itemH - Theme.s(2)
                        opacity: win.home ? 0 : 1
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        onClicked: win.go("")
                    }

                    // títulos de grupo del riel
                    Repeater {
                        model: win.groups
                        delegate: Label {
                            required property var modelData
                            required property int index
                            // En el inicio encabeza su grupo de tarjetas; con una página abierta, su grupo del riel
                            x: win.home ? body.homePad + Theme.s(2) : Theme.s(22)
                            y: win.home ? body.homeGroupY(index) + Theme.s(14) : body.groupY(index) + Theme.s(10)
                            Behavior on x { Anim { duration: 420 } }
                            Behavior on y { Anim { duration: 420 } }
                            text: modelData.title.toUpperCase()
                            color: Theme.textDim
                            font.pixelSize: Theme.s(10.5)
                            font.weight: Font.DemiBold
                            font.letterSpacing: Theme.s(0.8)
                        }
                    }

                    Repeater {
                        model: win.pages
                        delegate: NavCard {
                            required property var modelData
                            required property int index
                            info: modelData
                            selected: win.topKey === modelData.key
                            railMode: !win.home
                            readonly property int inGroup: win.groups[modelData.group].pages.findIndex(p => p.key === modelData.key)
                            readonly property real railY: body.groupY(modelData.group) + body.headH + inGroup * body.itemH
                            x: railMode ? Theme.s(10) : body.homePad + (inGroup % body.cols) * (body.cardW + body.gap)
                            y: railMode ? railY : body.homeGroupY(modelData.group) + body.homeHeadH + Math.floor(inGroup / body.cols) * (body.cardH + body.gap)
                            width: railMode ? body.railW - Theme.s(20) : body.cardW
                            height: railMode ? body.itemH - Theme.s(2) : body.cardH
                            Behavior on x { SequentialAnimation { PauseAnimation { duration: index * 14 } Anim { duration: 420 } } }
                            Behavior on y { SequentialAnimation { PauseAnimation { duration: index * 14 } Anim { duration: 420 } } }
                            Behavior on width { Anim { duration: 420 } }
                            Behavior on height { Anim { duration: 420 } }
                            onClicked: win.go(modelData.key)
                        }
                    }
                }

                // Buscador: entre el inicio y la grilla, o arriba del riel con una página abierta
                SettingsSearch {
                    id: search
                    z: 10
                    x: win.home ? (parent.width - width) / 2 : Theme.s(12)
                    y: win.home ? body.searchHomeY - navFlick.contentY : Theme.s(12)
                    width: win.home ? Theme.s(520) : body.railW - Theme.s(24)
                    Behavior on x { Anim { duration: 380 } }
                    Behavior on width { Anim { duration: 380 } }
                    Behavior on y { enabled: !navFlick.moving; Anim { duration: 380 } }
                    pages: win.pages
                    // Abre la página y, cuando ya se armó, va al ajuste y lo resalta
                    onChosen: (key, label, section) => { win.go(key); reveal.label = label; reveal.section = section; reveal.restart(); }
                    Timer {
                        id: reveal
                        property string label; property string section
                        interval: 380
                        onTriggered: if (pageLoader.item?.reveal) pageLoader.item.reveal(label, section)
                    }
                }

                // ---------- página ----------
                Item {
                    id: pageArea
                    anchors { fill: parent; leftMargin: body.railW }
                    opacity: win.home ? 0 : 1
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 220 } }

                    Loader {
                        id: pageLoader
                        anchors.fill: parent
                        active: !win.home
                        property string key: win.viewKey
                        onKeyChanged: if (key) { opacity = 0; slide.y = Theme.s(14); appear.restart(); }
                        // Lo que va después de la sub-página (p. ej. la app en notifications/app/<clave>)
                        Binding { target: pageLoader.item; property: "arg"; value: win.pageArg; when: pageLoader.item?.arg !== undefined }
                        Binding { target: pageLoader.item; property: "reservedRight"; value: body.showToc ? Theme.s(210) : 0; when: !!pageLoader.item }
                        transform: Translate { id: slide }
                        ParallelAnimation {
                            id: appear
                            NumberAnimation { target: pageLoader; property: "opacity"; to: 1; duration: 220 }
                            Anim { target: slide; property: "y"; to: 0; duration: 340 }
                        }
                        sourceComponent: ({
                            quick: quickC, display: displayC, network: networkC, bluetooth: bluetoothC, sound: soundC, "sound/sounds": systemSoundsC,
                            notifications: notificationsC, "notifications/app": notificationAppC, camera: cameraC, apps: appsC, lighting: lightingC,
                            appearance: appearanceC, themes: themesC, bar: barC, animations: animationsC, background: backgroundC,
                            keybinds: keybindsC, interface: interfaceC, calendar: calendarC, lock: lockC, services: servicesC,
                            monitor: monitorC, performance: performanceC, disks: cleanupC, update: updateC, about: aboutC
                        })[key] ?? null
                    }
                    Component { id: quickC; QuickPage {} }
                    Component { id: displayC; DisplayPage {} }
                    Component { id: networkC; NetworkPage {} }
                    Component { id: bluetoothC; BluetoothSettingsPage {} }
                    Component { id: soundC; SoundPage {} }
                    Component { id: systemSoundsC; SystemSoundsPage {} }
                    Component { id: notificationsC; NotificationsPage {} }
                    Component { id: notificationAppC; NotificationAppPage {} }
                    Component { id: cameraC; CameraPage {} }
                    Component { id: appsC; DefaultAppsPage {} }
                    Component { id: lightingC; LightingPage {} }
                    Component { id: appearanceC; AppearancePage {} }
                    Component { id: themesC; ThemesPage {} }
                    Component { id: barC; BarPage {} }
                    Component { id: animationsC; AnimationsPage {} }
                    Component { id: backgroundC; BackgroundPage {} }
                    Component { id: keybindsC; KeybindsPage {} }
                    Component { id: interfaceC; InterfacePage {} }
                    Component { id: calendarC; CalendarPage {} }
                    Component { id: lockC; LockPage {} }
                    Component { id: servicesC; ServicesPage {} }
                    Component { id: monitorC; MonitorPage {} }
                    Component { id: performanceC; PerformancePage {} }
                    Component { id: cleanupC; CleanupPage {} }
                    Component { id: updateC; UpdatePage {} }
                    Component { id: aboutC; AboutPage {} }
                }

                // ---------- On this page ----------
                Column {
                    id: toc
                    readonly property var pageItem: pageLoader.item
                    visible: body.showToc && (pageItem?.sections?.length ?? 0) > 1
                    anchors { right: parent.right; rightMargin: Theme.s(16) }
                    y: Theme.s(28)
                    width: Theme.s(180)
                    spacing: Theme.s(2)
                    Label { text: "ON THIS PAGE"; color: Theme.textDim; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(1); bottomPadding: Theme.s(8) }
                    Repeater {
                        model: toc.pageItem?.sections ?? []
                        delegate: Item {
                            id: entry
                            required property var modelData
                            readonly property bool on: toc.pageItem?.currentSection === modelData
                            width: toc.width; height: Theme.s(30)
                            Rectangle { width: Theme.s(2); height: parent.height; color: entry.on ? Theme.primary : Theme.line }
                            Label {
                                x: Theme.s(14); anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x
                                text: entry.modelData.title
                                color: entry.on ? Theme.textHi : th.containsMouse ? Theme.text : Theme.textDim
                                font.pixelSize: Theme.s(13)
                                font.weight: entry.on ? Font.Medium : Font.Normal
                            }
                            MouseArea { id: th; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: toc.pageItem.scrollTo(entry.modelData) }
                        }
                    }
                }
            }
        }
    }
}
