import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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
            name: Translation.tr("Lock & login"),
            icon: "lock",
            component: "LockConfig.qml"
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

    // Baja hasta la sección pedida: la página puede resolverla (scrollToSection devuelve true); si no, se
    // busca el elemento con ese título o texto y se resalta un momento.
    function scrollToPending() {
        if (!root.pendingSection) return;
        const page = pageLoader.item;
        const section = root.pendingSection;
        root.pendingSection = "";
        Qt.callLater(() => {
            if (page?.scrollToSection?.(section) === true) return;
            // Páginas con pestañas (Network, Sound): si el ajuste está en otra, primero se cambia.
            const tab = root.tabWithLabel(page, section);
            if (tab >= 0 && tab !== page.tab) page.tab = tab;
            root.revealLabel(page, section);
        });
    }

    function findLabelled(item, target, includeHidden) {
        for (const child of item.children) {
            if (!child.visible && !includeHidden) continue;
            const label = child.title ?? child.text;
            if (typeof label === "string" && root.normalize(label) === target) return child;
            const found = root.findLabelled(child, target, includeHidden);
            if (found) return found;
        }
        return null;
    }

    // Índice de la pestaña (page.tabContainers) que contiene ese título o texto; -1 si no hay pestañas.
    function tabWithLabel(page, label) {
        const target = root.normalize(Translation.tr(label));
        return (page?.tabContainers ?? []).findIndex(container => root.findLabelled(container, target, true) !== null);
    }

    // El recuadro sigue al elemento: recién abierta, la página sigue creciendo un rato (dispositivos, modos
    // Bluetooth, redes) y lo de abajo se corre. Se baja hasta él cuando su posición deja de moverse.
    function revealLabel(page, label) {
        if (!page?.contentItem) return;
        const target = root.findLabelled(page.contentItem, root.normalize(Translation.tr(label)));
        if (target) highlightComponent.createObject(page.contentItem, { page: page, target: target });
    }

    Component {
        id: highlightComponent
        Rectangle {
            id: highlight
            property var page
            property Item target
            property real lastY: -1
            property int stableTicks: 0
            property int ticks: 0
            property bool settled: false
            radius: Appearance.rounding.small
            color: "transparent"
            border.width: 2
            border.color: Appearance.colors.colPrimary
            opacity: 0

            function place() {
                if (!highlight.target || !highlight.page) {
                    highlight.destroy();
                    return;
                }
                const pos = highlight.target.mapToItem(highlight.page.contentItem, 0, 0);
                highlight.x = pos.x - 6;
                highlight.y = pos.y - 4;
                highlight.width = highlight.target.width + 12;
                highlight.height = highlight.target.height + 8;
                if (highlight.settled) return;
                const page = highlight.page;
                page.contentY = Math.max(0, Math.min(pos.y - 24, page.contentHeight - page.height));
                highlight.stableTicks = Math.abs(pos.y - highlight.lastY) < 1 ? highlight.stableTicks + 1 : 0;
                highlight.lastY = pos.y;
                // Quieto 150 ms (o 1,5 s como máximo): se muestra.
                highlight.ticks++;
                if (highlight.stableTicks >= 3 || highlight.ticks >= 30) highlight.settled = true;
            }

            Component.onCompleted: place()
            Timer {
                interval: 50
                repeat: true
                running: true
                onTriggered: highlight.place()
            }
            SequentialAnimation on opacity {
                running: highlight.settled
                NumberAnimation { to: 1; duration: 150 }
                PauseAnimation { duration: 1100 }
                NumberAnimation { to: 0; duration: 400 }
                ScriptAction { script: highlight.destroy() }
            }
        }
    }

    // --- Búsqueda de ajustes (Ctrl+F) -----------------------------------------------------------------------
    // El índice sale de las páginas mismas (scripts/settings/index_settings.py): todo ajuste nuevo es buscable.
    property var searchIndex: []
    property string searchQuery: ""
    property int searchSelected: 0
    readonly property var searchResults: root.runSearch(root.searchQuery)

    Process {
        running: true
        command: ["python3", Quickshell.shellPath("scripts/settings/index_settings.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.searchIndex = JSON.parse(text).entries;
                } catch (e) {}
            }
        }
    }

    function normalize(text) {
        return (text ?? "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }

    // Todas las palabras tienen que aparecer (en el ajuste, su sección o su página); primero lo que
    // empieza con la búsqueda y los ajustes concretos antes que las secciones.
    function runSearch(query) {
        const words = root.normalize(query).split(/\s+/).filter(w => w);
        if (words.length === 0) return [];
        const kindBonus = { setting: 6, section: 5, subsection: 4, page: 3 };
        const results = [];
        for (const entry of root.searchIndex) {
            const haystack = root.normalize(`${entry.label} ${entry.subsection} ${entry.section} ${entry.pageName}`);
            if (!words.every(w => haystack.includes(w))) continue;
            const label = root.normalize(entry.label);
            let score = kindBonus[entry.kind] ?? 0;
            if (label.startsWith(words[0])) score += 30;
            if (words.every(w => label.includes(w))) score += 20;
            score -= label.length / 100;
            results.push({ entry: entry, score: score });
        }
        return results.sort((a, b) => b.score - a.score).slice(0, 8).map(r => r.entry);
    }

    function openResult(entry) {
        if (!entry) return;
        searchField.text = "";
        searchField.focus = false;
        root.showPage(entry.kind === "page" ? entry.page : `${entry.page}#${entry.label}`);
    }

    Shortcut {
        sequence: StandardKey.Find
        onActivated: searchField.forceActiveFocus()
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
                spacing: 8

                Rectangle {
                    id: searchBox
                    implicitWidth: 300
                    implicitHeight: 36
                    radius: height / 2
                    color: Appearance.colors.colLayer1
                    border.width: searchField.activeFocus ? 2 : 0
                    border.color: Appearance.colors.colPrimary

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 12
                            rightMargin: 8
                        }
                        spacing: 8
                        MaterialSymbol {
                            text: "search"
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colSubtext
                        }
                        TextInput {
                            id: searchField
                            Layout.fillWidth: true
                            clip: true
                            color: Appearance.colors.colOnLayer1
                            selectionColor: Appearance.colors.colPrimaryContainer
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.small
                            onTextChanged: {
                                root.searchQuery = text;
                                root.searchSelected = 0;
                            }
                            Keys.onDownPressed: root.searchSelected = Math.min(root.searchSelected + 1, root.searchResults.length - 1)
                            Keys.onUpPressed: root.searchSelected = Math.max(root.searchSelected - 1, 0)
                            Keys.onReturnPressed: root.openResult(root.searchResults[root.searchSelected])
                            Keys.onEnterPressed: root.openResult(root.searchResults[root.searchSelected])
                            Keys.onEscapePressed: {
                                text = "";
                                focus = false;
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: searchField.text === ""
                                text: Translation.tr("Search settings (Ctrl+F)")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                        }
                        RippleButton {
                            visible: searchField.text !== ""
                            implicitWidth: 24
                            implicitHeight: 24
                            buttonRadius: Appearance.rounding.full
                            onClicked: searchField.text = ""
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: "close"
                                iconSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }

                    // Resultados debajo del campo
                    Popup {
                        id: resultsPopup
                        y: searchBox.height + 6
                        x: searchBox.width - width
                        width: 440
                        padding: 6
                        visible: searchField.activeFocus && root.searchQuery.trim() !== ""
                        closePolicy: Popup.NoAutoClose
                        background: Rectangle {
                            radius: Appearance.rounding.normal
                            color: Appearance.m3colors.m3surfaceContainerHigh
                            border.width: 1
                            border.color: Appearance.colors.colOutlineVariant
                        }
                        contentItem: ColumnLayout {
                            spacing: 2
                            StyledText {
                                visible: root.searchResults.length === 0
                                Layout.margins: 10
                                text: Translation.tr("No settings match")
                                color: Appearance.colors.colSubtext
                            }
                            Repeater {
                                model: root.searchResults
                                delegate: RippleButton {
                                    id: resultRow
                                    required property var modelData
                                    required property int index
                                    Layout.fillWidth: true
                                    implicitHeight: resultLayout.implicitHeight + 14
                                    buttonRadius: Appearance.rounding.small
                                    toggled: root.searchSelected === index
                                    colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                    onHoveredChanged: if (hovered) root.searchSelected = index
                                    onClicked: root.openResult(modelData)
                                    contentItem: RowLayout {
                                        id: resultLayout
                                        anchors {
                                            left: parent.left
                                            right: parent.right
                                            verticalCenter: parent.verticalCenter
                                            leftMargin: 10
                                            rightMargin: 10
                                        }
                                        spacing: 12
                                        MaterialSymbol {
                                            text: resultRow.modelData.icon || resultRow.modelData.pageIcon
                                            iconSize: Appearance.font.pixelSize.larger
                                            color: resultRow.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colPrimary
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            StyledText {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: resultRow.modelData.label
                                                color: resultRow.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                            }
                                            StyledText {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: [resultRow.modelData.pageName, resultRow.modelData.section, resultRow.modelData.subsection]
                                                    .filter((x, i) => x && (i === 0 || x !== resultRow.modelData.label)).join(" › ")
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                color: Appearance.colors.colSubtext
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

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
