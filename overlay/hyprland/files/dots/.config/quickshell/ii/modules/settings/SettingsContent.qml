import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Contenido de Settings (riel de navegación + página). Lo usan la ventana dentro del shell
 * (modules/ii/settingsWindow, la normal: una sola instancia, sin costo de memoria mientras está cerrada)
 * y settings.qml (proceso aparte, respaldo si el shell no corre).
 */
Item {
    id: root
    signal closeRequested()
    // Página inicial, por nombre de archivo sin .qml (p. ej. "SoundConfig"); vacío = la primera.
    // "Página#sección" además baja hasta esa sección (p. ej. "SoundConfig#equalizer"), si la página la conoce.
    property string startPage: ""
    property string pendingSection: root.startPage.split("#")[1] ?? ""
    property real contentPadding: 8
    property var pages: [
        {
            name: Translation.tr("Quick"),
            icon: "instant_mix",
            component: "QuickConfig.qml"
        },
        {
            name: Translation.tr("Display"),
            icon: "monitor",
            component: "DisplayConfig.qml"
        },
        {
            name: Translation.tr("Network"),
            icon: "lan",
            component: "NetworkConfig.qml"
        },
        {
            name: Translation.tr("Sound"),
            icon: "volume_up",
            component: "SoundConfig.qml"
        },
        {
            name: Translation.tr("Themes"),
            icon: "palette",
            component: "ThemesConfig.qml"
        },
        {
            name: Translation.tr("Calendar"),
            icon: "calendar_month",
            component: "CalendarConfig.qml"
        },
        {
            name: Translation.tr("General"),
            icon: "browse",
            component: "GeneralConfig.qml"
        },
        {
            name: Translation.tr("Bar"),
            icon: "toast",
            iconRotation: 180,
            component: "BarConfig.qml"
        },
        {
            name: Translation.tr("Background"),
            icon: "texture",
            component: "BackgroundConfig.qml"
        },
        {
            name: Translation.tr("Interface"),
            icon: "bottom_app_bar",
            component: "InterfaceConfig.qml"
        },
        {
            name: Translation.tr("Services"),
            icon: "settings",
            component: "ServicesConfig.qml"
        },
        {
            name: Translation.tr("Performance"),
            icon: "speed",
            component: "PerformanceConfig.qml"
        },
        {
            name: Translation.tr("Advanced"),
            icon: "construction",
            component: "AdvancedConfig.qml"
        },
        {
            name: Translation.tr("Update"),
            icon: "system_update_alt",
            component: "UpdateConfig.qml"
        },
        {
            name: Translation.tr("About"),
            icon: "info",
            component: "About.qml"
        }
    ]

    property int currentPage: root.pageIndex(root.startPage)

    function pageIndex(name) {
        const file = (name ?? "").split("#")[0];
        const index = file ? root.pages.findIndex(p => p.component === `${file}.qml`) : -1;
        return Math.max(0, index);
    }

    // Ventana ya abierta y alguien pide otra página (Details del sidebar, el atajo…).
    function showPage(name) {
        if (!name) return;
        const index = root.pageIndex(name);
        root.pendingSection = name.split("#")[1] ?? "";
        if (index === root.currentPage) root.scrollToPending();
        else root.currentPage = index;
    }

    function scrollToPending() {
        if (!root.pendingSection) return;
        const page = pageLoader.item;
        if (page?.scrollToSection) Qt.callLater(() => page.scrollToSection(root.pendingSection));
        root.pendingSection = "";
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: contentPadding
        }

        Keys.onPressed: (event) => {
            if (event.modifiers === Qt.ControlModifier) {
                if (event.key === Qt.Key_PageDown) {
                    root.currentPage = Math.min(root.currentPage + 1, root.pages.length - 1)
                    event.accepted = true;
                } 
                else if (event.key === Qt.Key_PageUp) {
                    root.currentPage = Math.max(root.currentPage - 1, 0)
                    event.accepted = true;
                }
                else if (event.key === Qt.Key_Tab) {
                    root.currentPage = (root.currentPage + 1) % root.pages.length;
                    event.accepted = true;
                }
                else if (event.key === Qt.Key_Backtab) {
                    root.currentPage = (root.currentPage - 1 + root.pages.length) % root.pages.length;
                    event.accepted = true;
                }
            }
        }

        Item { // Titlebar
            visible: Config.options?.windows.showTitlebar
            Layout.fillWidth: true
            Layout.fillHeight: false
            implicitHeight: Math.max(titleText.implicitHeight, windowControlsRow.implicitHeight)
            StyledText {
                id: titleText
                anchors {
                    left: Config.options.windows.centerTitle ? undefined : parent.left
                    horizontalCenter: Config.options.windows.centerTitle ? parent.horizontalCenter : undefined
                    verticalCenter: parent.verticalCenter
                    leftMargin: 12
                }
                color: Appearance.colors.colOnLayer0
                text: Translation.tr("Settings")
                font {
                    family: Appearance.font.family.title
                    pixelSize: Appearance.font.pixelSize.title
                    variableAxes: Appearance.font.variableAxes.title
                }
            }
            RowLayout { // Window controls row
                id: windowControlsRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                RippleButton {
                    buttonRadius: Appearance.rounding.full
                    implicitWidth: 35
                    implicitHeight: 35
                    onClicked: root.closeRequested()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "close"
                        iconSize: 20
                    }
                }
            }
        }

        RowLayout { // Window content with navigation rail and content pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: contentPadding
            Item {
                id: navRailWrapper
                Layout.fillHeight: true
                Layout.margins: 5
                implicitWidth: navRail.expanded ? 150 : fab.baseSize
                Behavior on implicitWidth {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                NavigationRail { // Window content with navigation rail and content pane
                    id: navRail
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                    }
                    spacing: 10
                    expanded: root.width > 900
                    
                    NavigationRailExpandButton {
                        focus: root.visible
                    }

                    FloatingActionButton {
                        id: fab
                        property bool justCopied: false
                        iconText: justCopied ? "check" : "edit"
                        buttonText: justCopied ? Translation.tr("Path copied") : Translation.tr("Config file")
                        expanded: navRail.expanded
                        downAction: () => {
                            Qt.openUrlExternally(`file://${Directories.shellConfigPath}`);
                        }
                        altAction: () => {
                            Quickshell.clipboardText = Directories.shellConfigPath;
                            fab.justCopied = true;
                            revertTextTimer.restart()
                        }

                        Timer {
                            id: revertTextTimer
                            interval: 1500
                            onTriggered: {
                                fab.justCopied = false;
                            }
                        }

                        StyledToolTip {
                            text: Translation.tr("Open the shell config file\nAlternatively right-click to copy path")
                        }
                    }

                    // Solo las pestañas scrollean: con muchas páginas la lista no cabe en la ventana.
                    StyledFlickable {
                        id: navTabsFlickable
                        Layout.fillHeight: true
                        Layout.topMargin: 25
                        implicitWidth: navTabs.implicitWidth
                        clip: true
                        contentWidth: width
                        contentHeight: navTabs.implicitHeight
                        interactive: contentHeight > height

                        NavigationRailTabArray {
                            id: navTabs
                            width: navTabsFlickable.width
                            currentIndex: root.currentPage
                            expanded: navRail.expanded
                            Repeater {
                                model: root.pages
                                NavigationRailButton {
                                    required property var index
                                    required property var modelData
                                    toggled: root.currentPage === index
                                    onPressed: root.currentPage = index;
                                    expanded: navRail.expanded
                                    buttonIcon: modelData.icon
                                    buttonIconRotation: modelData.iconRotation || 0
                                    buttonText: modelData.name
                                    showToggledHighlight: false
                                }
                            }
                        }

                        // Mantiene visible la pestaña activa al cambiar con Ctrl+PgUp/PgDn/Tab.
                        Connections {
                            target: root
                            function onCurrentPageChanged() {
                                const itemHeight = navTabs.implicitHeight / Math.max(1, root.pages.length);
                                const top = itemHeight * root.currentPage;
                                const f = navTabsFlickable;
                                if (top < f.contentY)
                                    f.contentY = top;
                                else if (top + itemHeight > f.contentY + f.height)
                                    f.contentY = Math.min(top + itemHeight - f.height, Math.max(0, f.contentHeight - f.height));
                            }
                        }
                    }
                }
            }
            Rectangle { // Content container
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Appearance.m3colors.m3surfaceContainerLow
                radius: Appearance.rounding.windowRounding - root.contentPadding

                Loader {
                    id: pageLoader
                    anchors.fill: parent
                    opacity: 1.0

                    active: Config.ready
                    onLoaded: root.scrollToPending()
                    Component.onCompleted: {
                        source = root.pages[root.currentPage].component
                    }

                    Connections {
                        target: root
                        function onCurrentPageChanged() {
                            switchAnim.complete();
                            switchAnim.start();
                        }
                    }

                    SequentialAnimation {
                        id: switchAnim

                        NumberAnimation {
                            target: pageLoader
                            properties: "opacity"
                            from: 1
                            to: 0
                            duration: 100
                            easing.type: Appearance.animation.elementMoveExit.type
                            easing.bezierCurve: Appearance.animationCurves.emphasizedFirstHalf
                        }
                        ParallelAnimation {
                            PropertyAction {
                                target: pageLoader
                                property: "source"
                                value: root.pages[root.currentPage].component
                            }
                            PropertyAction {
                                target: pageLoader
                                property: "anchors.topMargin"
                                value: 20
                            }
                        }
                        ParallelAnimation {
                            NumberAnimation {
                                target: pageLoader
                                properties: "opacity"
                                from: 0
                                to: 1
                                duration: 200
                                easing.type: Appearance.animation.elementMoveEnter.type
                                easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                            }
                            NumberAnimation {
                                target: pageLoader
                                properties: "anchors.topMargin"
                                to: 0
                                duration: 200
                                easing.type: Appearance.animation.elementMoveEnter.type
                                easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                            }
                        }
                    }
                }
            }
        }
    }
}
