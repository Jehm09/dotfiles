pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.pages

// Settings (Super+I, the controls button, `ipc call settings open <page>`).
// Home: wallpaper and monitors on top, search and every section in a grid. Opening one makes the cards
// fly left and form the rail; on the right of the page, "On this page". Ctrl+F searches.
Scope {
    id: root

    LazyLoader {
        active: GlobalState.settingsOpen

        FloatingWindow {
            id: win
            title: "Shell Settings"
            // Large and centered; Hyprland rules (Shortcuts.qml) make it float
            implicitWidth: Math.round((Screens.main?.width ?? 2560) * 0.62)
            implicitHeight: Math.round((Screens.main?.height ?? 1440) * 0.8)
            minimumSize: Qt.size(Theme.s(900), Theme.s(600))
            visible: true
            color: Theme.bg
            // Closed from Hyprland (Super+Q) or with Esc
            onClosed: GlobalState.settingsOpen = false

            property string page: GlobalState.settingsPage
            readonly property bool home: page === ""
            // Sub-pages (like a website: go in and come back): "sound/sounds", "notifications/app/<key>".
            // The rail marks the parent page; back (crumb, Alt+←, mouse back button) returns to it
            readonly property var parts: page.split("/")
            readonly property string topKey: parts[0]
            readonly property string viewKey: parts.slice(0, 2).join("/")
            readonly property string pageArg: parts.slice(2).join("/")
            // History like a browser: back (title bar button, Alt+←, mouse back button) returns to what
            // was seen before, home included. Without history (opened straight on a page) it goes up a level.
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
            // If it was already open on another workspace or monitor, bring it to the current one (as in end-4)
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

            // ---------- shortcuts ----------
            Shortcut { sequence: "Ctrl+F"; onActivated: search.open() }
            Shortcut { sequence: "Escape"; onActivated: { if (GlobalState.settingsModal) GlobalState.settingsModal.close(); else if (search.active) search.close(); else if (!win.home) win.up(); else GlobalState.settingsOpen = false; } }
            Shortcut { sequence: "Alt+Left"; onActivated: if (win.canGoBack) win.back() }
            TapHandler { acceptedButtons: Qt.BackButton; onTapped: if (win.canGoBack) win.back() }
            Shortcut { sequence: "Ctrl+W"; onActivated: GlobalState.settingsOpen = false }

            // ---------- title bar ----------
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
                readonly property real railTop: Theme.s(58)                    // below the search box
                readonly property real groupsTop: railTop + itemH + Theme.s(4)   // below "Home"
                readonly property real searchHomeY: Theme.s(24) + hero.height + Theme.s(20)
                readonly property real gridTop: searchHomeY + Theme.s(36) + Theme.s(6)
                readonly property real homePad: Theme.s(40)
                readonly property real cardW: (width - homePad * 2 - gap * (cols - 1)) / cols
                readonly property real cardH: Theme.s(62)
                readonly property real homeHeadH: Theme.s(36)                    // group title on the home page
                // Home: each group is a title and its cards, in rows of `cols`
                function homeGroupY(gi) { return gridTop + win.groups.slice(0, gi).reduce((acc, g) => acc + homeHeadH + Math.ceil(g.pages.length / cols) * (cardH + gap), 0); }
                readonly property bool showToc: !win.home && width > Theme.s(1150)
                HoverHandler { id: bodyHover }
                function groupY(gi) { return groupsTop + win.groups.slice(0, gi).reduce((acc, g) => acc + headH + g.pages.length * itemH, 0); }

                // Rail background
                Rectangle {
                    x: win.home ? -width : 0
                    width: body.railW; height: parent.height
                    color: Theme.layer1
                    Behavior on x { Anim { duration: Theme.ms(260) } }
                    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.line }

                    // Who: user, machine and uptime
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
                        // Pencil on hover; click = change it. Outside Avatar: what's inside hides with a picture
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

                // ---------- cards / rail ----------
                // The same pieces: on home they're a grid and when a page opens they slide (staggered)
                // into their place on the rail.
                Flickable {
                    id: navFlick
                    anchors { top: parent.top; left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: win.home ? 0 : Theme.s(62) }
                    contentHeight: win.home ? body.homeGroupY(win.groups.length) + Theme.s(24)
                        : body.groupY(win.groups.length) + Theme.s(12)
                    // With a page open the rail only scrolls with the mouse over it: otherwise the wheel the page
                    // lets through at its top or bottom (and the one landing on "On this page") scrolled it
                    interactive: win.home || bodyHover.point.position.x < body.railW
                    clip: true
                    maximumFlickVelocity: Theme.s(3500)

                    // When a page opens the rail scrolls just enough to show the chosen one (otherwise it keeps the
                    // home grid's offset and the bottom ones, like About, end up out of view)
                    function revealCurrent() {
                        if (win.home || !win.current) return;
                        const idx = win.groups[win.current.group].pages.findIndex(p => p.key === win.current.key);
                        const top = body.groupY(win.current.group) + body.headH + idx * body.itemH;
                        const maxY = Math.max(0, contentHeight - height);
                        let y = Math.min(contentY, maxY);
                        // If it's the first of its group, show the title too (and "Home", in the first group)
                        const above = idx > 0 ? 0 : body.headH + (win.current.group === 0 ? body.groupsTop - body.railTop : 0);
                        // The search box covers the top; some breathing room at the bottom
                        if (top - above < y + body.railTop) y = top - above - body.railTop;
                        else if (top + body.itemH > y + height - Theme.s(8)) y = top + body.itemH - height + Theme.s(8);
                        railScroll.to = Math.max(0, Math.min(maxY, y));
                        railScroll.restart();
                    }
                    Anim { id: railScroll; target: navFlick; property: "contentY"; duration: Theme.ms(280) }
                    Connections {
                        target: win
                        function onTopKeyChanged() { Qt.callLater(navFlick.revealCurrent); }
                        function onHomeChanged() { Qt.callLater(navFlick.revealCurrent); }
                    }
                    Component.onCompleted: Qt.callLater(revealCurrent)

                    // ---------- home: displays + colors ----------
                    HomeHero {
                        id: hero
                        x: body.homePad
                        y: Theme.s(24) + (win.home ? 0 : -Theme.s(30))
                        width: body.width - body.homePad * 2
                        height: implicitHeight
                        opacity: win.home ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }
                        Behavior on y { Anim { duration: Theme.ms(260) } }
                        onOpenPage: key => win.go(key)
                    }

                    // "Home" above the rail
                    NavCard {
                        info: ({ icon: "home", title: "Home" })
                        railMode: true
                        x: Theme.s(10); y: body.railTop
                        width: body.railW - Theme.s(20); height: body.itemH - Theme.s(2)
                        opacity: win.home ? 0 : 1
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
                        onClicked: win.go("")
                    }

                    // rail group titles
                    Repeater {
                        model: win.groups
                        delegate: Label {
                            required property var modelData
                            required property int index
                            // On home it heads its group of cards; with a page open, its rail group
                            x: win.home ? body.homePad + Theme.s(2) : Theme.s(22)
                            y: win.home ? body.homeGroupY(index) + Theme.s(14) : body.groupY(index) + Theme.s(10)
                            Behavior on x { Anim { duration: Theme.ms(280) } }
                            Behavior on y { Anim { duration: Theme.ms(280) } }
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
                            Behavior on x { SequentialAnimation { PauseAnimation { duration: Theme.ms(index * 4) } Anim { duration: Theme.ms(280) } } }
                            Behavior on y { SequentialAnimation { PauseAnimation { duration: Theme.ms(index * 4) } Anim { duration: Theme.ms(280) } } }
                            Behavior on width { Anim { duration: Theme.ms(280) } }
                            Behavior on height { Anim { duration: Theme.ms(280) } }
                            onClicked: win.go(modelData.key)
                        }
                    }
                }

                // Search box: between home and the grid, or above the rail with a page open
                SettingsSearch {
                    id: search
                    z: 10
                    x: win.home ? (parent.width - width) / 2 : Theme.s(12)
                    y: win.home ? body.searchHomeY - navFlick.contentY : Theme.s(12)
                    width: win.home ? Theme.s(520) : body.railW - Theme.s(24)
                    Behavior on x { Anim { duration: Theme.ms(260) } }
                    Behavior on width { Anim { duration: Theme.ms(260) } }
                    Behavior on y { enabled: !navFlick.moving; Anim { duration: Theme.ms(260) } }
                    pages: win.pages
                    // Opens the page and, once built, goes to the setting and highlights it
                    onChosen: (key, label, section) => { win.go(key); reveal.label = label; reveal.section = section; reveal.restart(); }
                    Timer {
                        id: reveal
                        property string label; property string section
                        interval: Theme.ms(260)
                        onTriggered: if (pageLoader.status === Loader.Loading) restart(); else if (pageLoader.item?.reveal) pageLoader.item.reveal(label, section)
                    }
                }

                // ---------- page ----------
                Item {
                    id: pageArea
                    anchors { fill: parent; leftMargin: body.railW }
                    opacity: win.home ? 0 : 1
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.ms(160) } }

                    Loader {
                        id: pageLoader
                        anchors.fill: parent
                        active: !win.home
                        asynchronous: true      // built in slices: whole, a page froze the window ~90 ms
                        property string key: win.viewKey
                        onKeyChanged: if (key) { appear.stop(); opacity = 0; slide.y = Theme.s(14); }
                        onLoaded: appear.restart()
                        // What comes after the sub-page (e.g. the app in notifications/app/<key>)
                        Binding { target: pageLoader.item; property: "arg"; value: win.pageArg; when: pageLoader.item?.arg !== undefined }
                        Binding { target: pageLoader.item; property: "reservedRight"; value: body.showToc ? Theme.s(210) : 0; when: !!pageLoader.item }
                        transform: Translate { id: slide }
                        ParallelAnimation {
                            id: appear
                            NumberAnimation { target: pageLoader; property: "opacity"; to: 1; duration: Theme.ms(160) }
                            Anim { target: slide; property: "y"; to: 0; duration: Theme.ms(160) }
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
