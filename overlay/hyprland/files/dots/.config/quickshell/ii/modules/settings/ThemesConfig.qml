import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * Temas: colores del fondo (matugen) o un tema fijo de scripts/colors/themes/themes.json, uno oscuro y
 * uno claro (el modo claro/oscuro decide cuál se usa). También la transición al cambiar colores.
 * También accesible desde el buscador: /theme tokyo dark.
 */
ContentPage {
    id: page
    forceWidth: true
    // Ancho de la ventana (no los 600 px del resto de páginas): entran 3 columnas con el nombre completo.
    baseWidth: Math.max(600, width - 48)

    property var themes: []
    // Agrupados por tono (neutros, rojos, dorados, verdes, cian, azules, violetas, rosas) y, dentro de cada
    // grupo, del más oscuro al más claro (los claros: del más blanco al más oscuro).
    readonly property var darkGroups: page.groupByHue(themes.filter(t => t.mode === "dark"), false)
    readonly property var lightGroups: page.groupByHue(themes.filter(t => t.mode === "light"), true)

    // Tono que define al tema: el del fondo si tiene color, si no el del acento; sin color = neutro (0).
    function hueGroup(theme) {
        const bg = Qt.color(theme.bg);
        const accent = Qt.color(theme.primary);
        const key = bg.hslSaturation >= 0.2 ? bg : accent;
        if (key.hslSaturation < 0.15 || key.hslHue < 0) return 0;
        const h = key.hslHue * 360;
        if (h < 15 || h >= 345) return 1;
        if (h < 65) return 2;
        if (h < 165) return 3;
        if (h < 200) return 4;
        if (h < 255) return 5;
        if (h < 290) return 6;
        return 7;
    }

    function groupByHue(list, lightFirst) {
        const groups = [[], [], [], [], [], [], [], []];
        for (const theme of list) groups[page.hueGroup(theme)].push(theme);
        const order = lightFirst ? (a, b) => page.luminance(b.bg) - page.luminance(a.bg)
                                 : (a, b) => page.luminance(a.bg) - page.luminance(b.bg);
        return groups.filter(g => g.length > 0).map(g => g.sort(order));
    }

    function luminance(hex) {
        const c = Qt.color(hex);
        const lin = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b);
    }
    readonly property bool themeSource: Config.options.appearance.palette.source === "theme"
    property string pendingMode: ""

    FileView {
        path: FileUtils.trimFileProtocol(`${Directories.scriptPath}/colors/themes/themes.json`)
        // Recarga sola si cambia la lista con Settings abierto.
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                page.themes = JSON.parse(text()).themes;
            } catch (e) {
                console.warn("[ThemesConfig] themes.json inválido:", e);
            }
        }
    }

    // switchwall lee config.json con jq: se espera a que Settings termine de escribirlo.
    Timer {
        id: applyColorsTimer
        interval: 400
        onTriggered: {
            const modeArg = page.pendingMode ? ` --mode ${page.pendingMode}` : "";
            Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --noswitch${modeArg}`]);
            page.pendingMode = "";
        }
    }

    // Elegir un tema lo deja como el de su modo y pasa a ese modo (tocar Latte → claro).
    function selectTheme(theme) {
        if (theme.mode === "dark") Config.options.appearance.palette.theme.dark = theme.id;
        else Config.options.appearance.palette.theme.light = theme.id;
        Config.options.appearance.palette.source = "theme";
        page.pendingMode = theme.mode;
        applyColorsTimer.restart();
    }

    function selectWallpaperSource() {
        Config.options.appearance.palette.source = "wallpaper";
        page.pendingMode = "";
        applyColorsTimer.restart();
    }

    component SwatchDots: Row {
        id: dots
        property var colors: []
        spacing: 4
        Repeater {
            model: dots.colors
            delegate: Rectangle {
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: modelData
            }
        }
    }

    // Un bloque de 3 columnas por grupo de tono, separados por una línea.
    component ThemeGroups: ColumnLayout {
        id: groupsColumn
        property var groups: []
        Layout.fillWidth: true
        spacing: 10
        Repeater {
            model: groupsColumn.groups
            delegate: ColumnLayout {
                id: groupBlock
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    visible: groupBlock.index > 0
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Appearance.colors.colOutlineVariant
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: 8
                    rowSpacing: 8
                    Repeater {
                        model: groupBlock.modelData
                        delegate: ThemeCard {
                            required property var modelData
                            theme: modelData
                        }
                    }
                }
            }
        }
    }

    // Tarjeta de tema con su fondo, su texto y sus colores reales.
    component ThemeCard: RippleButton {
        id: card
        required property var theme
        // Activo = el que se está viendo ahora; elegido = el guardado para su modo (claro u oscuro).
        readonly property bool chosen: theme.mode === "dark"
            ? Config.options.appearance.palette.theme.dark === theme.id
            : Config.options.appearance.palette.theme.light === theme.id
        readonly property bool active: page.themeSource && chosen && (Appearance.m3colors.darkmode === (theme.mode === "dark"))
        Layout.fillWidth: true
        Layout.preferredWidth: 1 // reparte el ancho por igual entre columnas
        implicitHeight: 44
        buttonRadius: Appearance.rounding.small
        colBackground: theme.bg
        colBackgroundHover: theme.surface0
        colRipple: theme.surface1
        onClicked: page.selectTheme(theme)

        contentItem: Item {
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.theme.name
                    color: card.theme.fg
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: Appearance.font.pixelSize.small
                }
                MaterialSymbol {
                    visible: card.chosen && page.themeSource
                    text: "check"
                    iconSize: Appearance.font.pixelSize.normal
                    color: card.theme.primary
                }
                SwatchDots {
                    colors: [card.theme.fg, card.theme.primary, card.theme.secondary, card.theme.tertiary,
                        card.theme.success, card.theme.error]
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Appearance.rounding.small
            color: "transparent"
            border.width: card.active ? 2 : 1
            border.color: card.active ? Appearance.colors.colPrimary : ColorUtils.transparentize(card.theme.fgDim, 0.75)
        }
    }

    // --- Motor de colores: de dónde salen y a qué archivos se escriben ------------------------------------
    // Miniatura del fondo (scripts/colors/wallpaper_preview.sh): el original puede pesar 10+ MB.
    FileView {
        id: previewInfo
        path: `${Directories.state}/user/generated/wallpaper/preview.txt`.replace("file://", "")
        watchChanges: true
        onFileChanged: reload()
    }
    readonly property string wallpaperThumb: {
        const [image, thumb] = (previewInfo.loaded ? previewInfo.text().trim() : "").split("\n");
        return image === Config.options.background.wallpaperPath && thumb ? thumb : Config.options.background.wallpaperPath;
    }
    property var allTargets: []
    // Con un tema fijo, VS Code y sus forks no se pintan (solo con los colores del fondo).
    readonly property var targets: page.themeSource ? page.allTargets.filter(t => t.engine !== "wallpaper-only") : page.allTargets
    Process {
        id: targetsProc
        running: true
        command: ["python3", `${Directories.scriptPath}/colors/theming_targets.py`.replace("file://", "")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.allTargets = JSON.parse(text).targets;
                } catch (e) {}
            }
        }
    }
    // Al aplicar un tema o fondo se reescriben: se vuelve a leer para mostrar "hace un momento".
    Connections {
        target: Appearance.m3colors
        function onM3primaryChanged() { targetsRefresh.restart(); }
    }
    Timer {
        id: targetsRefresh
        interval: 2500
        onTriggered: targetsProc.running = true
    }

    function relativeTime(ms) {
        DateTime.time;
        if (!ms) return Translation.tr("not written yet");
        const minutes = Math.floor((Date.now() - ms) / 60000);
        if (minutes < 1) return Translation.tr("just now");
        if (minutes < 60) return Translation.tr("%1 min ago").arg(minutes);
        const hours = Math.floor(minutes / 60);
        if (hours < 24) return Translation.tr("%1 h ago").arg(hours);
        return Translation.tr("%1 d ago").arg(Math.floor(hours / 24));
    }

    readonly property var activeTheme: {
        const id = Appearance.m3colors.darkmode ? Config.options.appearance.palette.theme.dark : Config.options.appearance.palette.theme.light;
        return page.themes.find(t => t.id === id) ?? null;
    }

    ContentSection {
        icon: "auto_awesome"
        title: Translation.tr("Theming engine")

        // Fuente → motor → archivos, como un diagrama.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: flowRow.implicitHeight + 40
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer2
            border.width: 1
            border.color: Appearance.colors.colOutlineVariant

            RowLayout {
                id: flowRow
                anchors.centerIn: parent
                spacing: 14

                // Fuente → motor → archivos: tres nodos iguales (arriba lo visual, abajo el nombre), así queda
                // simétrico; el motor se distingue solo por el borde.
                FlowNode {
                    label: page.themeSource ? (page.activeTheme?.name ?? Translation.tr("Theme")) : Translation.tr("Wallpaper")
                    // Fondo: su miniatura. Tema: solo el ícono con el color del tema (sin caja propia, como los otros nodos).
                    Item {
                        anchors.centerIn: parent
                        width: 64
                        height: 40
                        StyledImage {
                            id: sourceImage
                            visible: !page.themeSource
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectCrop
                            source: page.themeSource ? "" : page.wallpaperThumb
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: sourceImage.width
                                    height: sourceImage.height
                                    radius: Appearance.rounding.verysmall
                                }
                            }
                        }
                        MaterialSymbol {
                            visible: page.themeSource
                            anchors.centerIn: parent
                            text: "palette"
                            iconSize: Appearance.font.pixelSize.huge
                            color: page.activeTheme?.primary ?? Appearance.colors.colPrimary
                        }
                    }
                }

                FlowDots {}

                FlowNode {
                    highlighted: true
                    label: page.themeSource ? Translation.tr("Theme builder") : "Matugen"
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        Repeater {
                            model: [Appearance.m3colors.m3primary, Appearance.m3colors.m3secondary, Appearance.m3colors.m3tertiary,
                                    Appearance.m3colors.m3primaryContainer, Appearance.m3colors.m3surfaceContainerHighest, Appearance.m3colors.m3error]
                            delegate: Rectangle {
                                required property color modelData
                                width: 11
                                height: 11
                                radius: 6
                                color: modelData
                                border.width: 1
                                border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.8)
                            }
                        }
                    }
                }

                FlowDots {}

                FlowNode {
                    label: Translation.tr("%1 files").arg(page.targets.filter(t => t.exists).length)
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "description"
                        iconSize: Appearance.font.pixelSize.huge
                        color: Appearance.colors.colOnLayer1
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: 6
            wrapMode: Text.WordWrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: page.themeSource
                ? Translation.tr("The chosen theme's palette is turned into Material colors and written into these files when you switch theme or Light/Dark. Click one to open it:")
                : Translation.tr("When you change the wallpaper, Matugen extracts its colors and writes them into these files. Click one to open it:")
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: 6
            rowSpacing: 6
            Repeater {
                model: page.targets
                delegate: RippleButton {
                    id: targetChip
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: chipRow.implicitHeight + 16
                    buttonRadius: Appearance.rounding.small
                    colBackground: Appearance.colors.colLayer2
                    colBackgroundHover: Appearance.colors.colLayer2Hover
                    enabled: modelData.exists
                    onClicked: Quickshell.execDetached([`${Directories.scriptPath}/open-in-editor.sh`.replace("file://", ""), modelData.path])
                    contentItem: RowLayout {
                        id: chipRow
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: 10
                            rightMargin: 10
                        }
                        spacing: 10
                        MaterialSymbol {
                            text: targetChip.modelData.icon
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colPrimary
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: targetChip.modelData.name
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colOnLayer2
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: `${targetChip.modelData.file} · ${page.relativeTime(targetChip.modelData.modified)}`
                                font.family: Appearance.font.family.monospace
                                font.pixelSize: Appearance.font.pixelSize.smallest
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                    StyledToolTip {
                        text: targetChip.modelData.path
                    }
                }
            }
        }
    }

    // Nodo del diagrama: misma caja para los tres, con lo visual arriba y el nombre abajo.
    component FlowNode: Rectangle {
        id: node
        property string label
        property bool highlighted: false
        default property alias visual: visualArea.data
        implicitWidth: 150
        implicitHeight: 92
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1
        border.width: highlighted ? 1.5 : 0
        border.color: Appearance.colors.colPrimary
        Item {
            id: visualArea
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: 10
            }
            height: 44
        }
        StyledText {
            anchors {
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
                bottomMargin: 10
            }
            width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: node.label
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: node.highlighted ? Font.Medium : Font.Normal
            color: Appearance.colors.colOnLayer1
        }
    }

    // Tres puntos que se encienden en secuencia: el flujo de colores entre un paso y otro.
    component FlowDots: Row {
        id: dots
        spacing: 5
        property int lit: 0
        Timer {
            running: dots.visible
            repeat: true
            interval: 350
            onTriggered: dots.lit = (dots.lit + 1) % 3
        }
        Repeater {
            model: 3
            delegate: Rectangle {
                required property int index
                width: 5
                height: 5
                radius: 3
                color: Appearance.colors.colPrimary
                opacity: index === dots.lit ? 1 : 0.25
                Behavior on opacity {
                    NumberAnimation { duration: 250 }
                }
            }
        }
    }

    ContentSection {
        icon: "palette"
        title: Translation.tr("Theme")

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("Pick one dark and one light theme: the Light/Dark toggle switches between them. Colors reach the shell, Hyprland, GTK, Qt apps (Dolphin, system dialogs) and kitty. From the launcher: %1theme tokyo dark").arg(Config.options.search.prefix.action)
        }

        // Colores del fondo de pantalla (matugen / Material You).
        RippleButton {
            id: wallpaperCard
            readonly property bool active: !page.themeSource
            Layout.fillWidth: true
            implicitHeight: 64
            buttonRadius: Appearance.rounding.small
            onClicked: page.selectWallpaperSource()

            contentItem: Item {
                StyledImage {
                    id: wallpaperImage
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    source: page.wallpaperThumb
                    sourceSize.width: 800
                    cache: true
                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: wallpaperImage.width
                            height: wallpaperImage.height
                            radius: Appearance.rounding.small
                        }
                    }
                }
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 12
                    radius: Appearance.rounding.small
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
                    implicitWidth: wallpaperRow.implicitWidth + 20
                    implicitHeight: wallpaperRow.implicitHeight + 10
                    RowLayout {
                        id: wallpaperRow
                        anchors.centerIn: parent
                        spacing: 10
                        StyledText {
                            text: Translation.tr("Wallpaper (Matugen)")
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: Appearance.font.pixelSize.small
                        }
                        SwatchDots {
                            visible: wallpaperCard.active
                            colors: [Appearance.m3colors.m3onSurface, Appearance.m3colors.m3primary, Appearance.m3colors.m3secondary,
                                Appearance.m3colors.m3tertiary, Appearance.m3colors.m3success ?? Appearance.m3colors.m3tertiary,
                                Appearance.m3colors.m3error]
                        }
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Appearance.rounding.small
                color: "transparent"
                border.width: wallpaperCard.active ? 2 : 0
                border.color: Appearance.colors.colPrimary
            }
            StyledToolTip {
                text: Translation.tr("Colors generated from the wallpaper (Material You)")
            }
        }

        ContentSubsection {
            title: Translation.tr("Dark")
            ThemeGroups {
                groups: page.darkGroups
            }
        }

        ContentSubsection {
            title: Translation.tr("Light")
            ThemeGroups {
                groups: page.lightGroups
            }
        }
    }

    // Opciones de los colores del fondo: solo aplican con "Wallpaper (Matugen)".
    ContentSection {
        visible: !page.themeSource
        icon: "wallpaper"
        title: Translation.tr("Wallpaper colors")

        ConfigSelectionArray {
            currentValue: Config.options.appearance.palette.type
            onSelected: newValue => {
                Config.options.appearance.palette.type = newValue;
                Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --noswitch`]);
            }
            options: [
                { "value": "auto", "displayName": Translation.tr("Auto") },
                { "value": "scheme-content", "displayName": Translation.tr("Content") },
                { "value": "scheme-expressive", "displayName": Translation.tr("Expressive") },
                { "value": "scheme-fidelity", "displayName": Translation.tr("Fidelity") },
                { "value": "scheme-fruit-salad", "displayName": Translation.tr("Fruit Salad") },
                { "value": "scheme-monochrome", "displayName": Translation.tr("Monochrome") },
                { "value": "scheme-neutral", "displayName": Translation.tr("Neutral") },
                { "value": "scheme-rainbow", "displayName": Translation.tr("Rainbow") },
                { "value": "scheme-tonal-spot", "displayName": Translation.tr("Tonal Spot") },
                { "value": "scheme-vibrant", "displayName": Translation.tr("Vibrant") }
            ]
        }

        ConfigSlider {
            buttonIcon: "brightness_empty"
            text: Translation.tr("Dark surfaces")
            visible: Appearance.m3colors.darkmode
            value: Config.options.appearance.darkModeSurfaces
            from: 0
            to: 5
            stepSize: 0.5
            usePercentTooltip: false
            stopIndicatorValues: [0, 2.5, 5]
            onValueChanged: {
                // Al abrir Settings el slider recibe su valor inicial y eso también dispara esto:
                // sin este corte, abrir Settings regeneraba los colores (y lanzaba la transición).
                if (Math.abs(value - Config.options.appearance.darkModeSurfaces) < 0.001) return;
                Config.options.appearance.darkModeSurfaces = value;
                MaterialThemeLoader.reapplyTheme();
                darkSurfacesRegen.restart();
            }
        }
        Timer {
            id: darkSurfacesRegen
            interval: 800
            onTriggered: Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --noswitch`])
        }
    }

    ContentSection {
        icon: "animation"
        title: Translation.tr("Transition")

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("When colors change (light/dark, theme, wallpaper) the screen is frozen while everything updates and then revealed already changed.")
        }

        ConfigSelectionArray {
            currentValue: Config.options.appearance.themeTransition
            onSelected: newValue => {
                Config.options.appearance.themeTransition = newValue;
            }
            options: [
                { "value": "circle", "displayName": Translation.tr("Circle from the cursor"), "icon": "radio_button_unchecked" },
                { "value": "fade", "displayName": Translation.tr("Fade"), "icon": "gradient" },
                { "value": "none", "displayName": Translation.tr("None"), "icon": "block" }
            ]
        }

        ConfigSpinBox {
            visible: Config.options.appearance.themeTransition !== "none"
            icon: "timer"
            text: Translation.tr("Duration (ms)")
            value: Config.options.appearance.themeTransitionDuration
            from: 200
            to: 2000
            stepSize: 50
            onValueChanged: {
                Config.options.appearance.themeTransitionDuration = value;
            }
        }
    }
}
