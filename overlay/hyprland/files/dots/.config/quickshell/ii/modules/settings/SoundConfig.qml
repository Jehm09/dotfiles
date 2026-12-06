pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import Quickshell.Io
import QtQuick.Shapes
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * Sonido al estilo de Windows 11: elegir dónde suena (salida) y desde dónde se graba (entrada), el
 * volumen de cada uno, un medidor para probar el micrófono y el mezclador por app. Reemplaza a
 * pavucontrol-qt como "Details" del diálogo de volumen del sidebar. Dos pestañas: Output (dispositivo,
 * ecualizador y apps que suenan) e Input (micrófono y apps que graban).
 */
ContentPage {
    id: page
    forceWidth: true

    // Sin trackear, los nodos no traen volumen ni mute.
    PwObjectTracker {
        objects: [...Audio.outputDevices, ...Audio.inputDevices, ...Audio.outputAppNodes, ...Audio.inputAppNodes]
    }

    // Nivel del micrófono para la barra de prueba (pico de cualquier canal).
    PwNodePeakMonitor {
        id: micPeak
        node: Audio.source
        enabled: page.visible && page.tab === 1 && !!Audio.source
    }

    // Modos de los auriculares Bluetooth (scripts/audio/bt_profiles.py), por id de dispositivo.
    readonly property string btScript: Quickshell.shellPath("scripts/audio/bt_profiles.py")
    property var btCards: ({})
    property string switchingMode: ""
    // Mientras cambia de modo, PipeWire borra el nodo del auricular y crea otro: por un momento el
    // predeterminado pasa a otro dispositivo. Se congela la tarjeta con lo que había (nombre, ícono,
    // modos) hasta que el auricular vuelve a ser el predeterminado, para que no parezca que se desconectó.
    property var switching: null

    function others(devices, current) {
        return devices.filter(d => d !== current);
    }

    function cardOf(node) {
        return page.btCards[String(node?.properties?.["device.id"] ?? "")] ?? null;
    }

    function reloadModes() {
        if (!btListProc.running) btListProc.running = true;
    }

    function setMode(card, profile, node, input) {
        page.switchingMode = profile;
        page.switching = {
            input: input,
            deviceId: card.deviceId,
            name: Audio.friendlyDeviceName(node),
            icon: page.deviceIcon(node, input),
            card: card
        };
        switchTimeout.restart();
        btSetProc.command = ["python3", page.btScript, "set", card.card, profile];
        btSetProc.running = true;
    }

    function checkSwitchDone() {
        if (!page.switching || btSetProc.running) return;
        const node = page.switching.input ? Audio.source : Audio.sink;
        if (String(node?.properties?.["device.id"] ?? "") === page.switching.deviceId) page.finishSwitch();
    }

    function finishSwitch() {
        page.switching = null;
        page.switchingMode = "";
        switchTimeout.stop();
    }

    // Si el auricular no vuelve a ser el predeterminado, no se queda la tarjeta congelada.
    Timer {
        id: switchTimeout
        interval: 8000
        onTriggered: page.finishSwitch()
    }

    Component.onCompleted: page.reloadModes()
    // Cambiar de modo crea otro nodo (sink/source): se vuelve a leer al cambiar el dispositivo.
    Connections {
        target: Audio
        function onSinkChanged() { page.reloadModes(); page.checkSwitchDone(); }
        function onSourceChanged() { page.reloadModes(); page.checkSwitchDone(); }
    }

    Process {
        id: btListProc
        command: ["python3", page.btScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (!result.ok) return;
                    const byId = {};
                    for (const card of result.cards) byId[card.deviceId] = card;
                    page.btCards = byId;
                } catch (e) {}
            }
        }
    }

    Process {
        id: btSetProc
        onExited: {
            page.reloadModes();
            page.checkSwitchDone();
        }
    }

    // --- Ecualizador (scripts/audio/equalizer.py) ---------------------------------------------------------
    readonly property string eqScript: Quickshell.shellPath("scripts/audio/equalizer.py")
    property var eq: ({ enabled: false, freqs: [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], presets: {}, limit: 12 })
    property var eqGains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property string eqPreset: "Flat"
    property bool eqToggling: false

    function setEqGain(index, value) {
        const gains = page.eqGains.slice();
        gains[index] = Math.round(value * 2) / 2; // pasos de 0,5 dB
        page.eqGains = gains;
        page.eqPreset = page.presetMatching(gains);
        eqApplyDebounce.restart();
    }

    function setEqPreset(name) {
        page.eqGains = page.eq.presets[name].slice();
        page.eqPreset = name;
        eqApplyDebounce.restart();
    }

    function presetMatching(gains) {
        for (const name of Object.keys(page.eq.presets ?? {}))
            if (page.eq.presets[name].every((g, i) => g === gains[i])) return name;
        return "Custom";
    }

    function toggleEq(on) {
        page.eqToggling = true;
        eqToggleProc.command = ["python3", page.eqScript, on ? "enable" : "disable"];
        eqToggleProc.running = true;
    }

    Process {
        id: eqStatusProc
        running: true
        command: ["python3", page.eqScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const result = JSON.parse(text);
                    if (!result.ok) return;
                    page.eq = result;
                    page.eqGains = result.gains;
                    page.eqPreset = result.preset;
                } catch (e) {}
            }
        }
    }
    // Mientras se arrastra una banda: se aplica cuando el dedo se detiene un momento.
    Timer {
        id: eqApplyDebounce
        interval: 120
        onTriggered: Quickshell.execDetached(["python3", page.eqScript, "set", ...page.eqGains.map(String), "--preset", page.eqPreset])
    }
    Process {
        id: eqToggleProc
        onExited: {
            page.eqToggling = false;
            eqStatusProc.running = true;
        }
    }

    property int tab: 0  // 0 = Output, 1 = Input
    // Al hacer clic la barra rompe su enlace con tab: se sincroniza a mano (también al cambiar desde fuera).
    onTabChanged: if (tabBar.currentIndex !== tab) tabBar.currentIndex = tab
    // Pestañas para SettingsContent: busca en qué pestaña está un ajuste ("SoundConfig#equalizer", búsqueda).
    readonly property var tabContainers: [outputTab, inputTab]

    // "SoundConfig#output" / "#input" (Details de los diálogos de volumen del sidebar): abre esa pestaña.
    function scrollToSection(name) {
        const index = ["output", "input"].indexOf(name.toLowerCase());
        if (index < 0) return false;
        page.tab = index;
        page.contentY = 0;
        return true;
    }

    function freqLabel(freq) {
        return freq >= 1000 ? `${freq / 1000}k` : `${freq}`;
    }

    function deviceIcon(node, input) {
        const text = `${node?.name ?? ""} ${node?.description ?? ""} ${node?.properties?.["device.form-factor"] ?? ""}`.toLowerCase();
        if (text.includes("bluez") || text.includes("bluetooth")) return input ? "headset_mic" : "bluetooth";
        if (text.includes("headset")) return "headset_mic";
        if (text.includes("headphone")) return "headphones";
        if (text.includes("hdmi") || text.includes("displayport")) return "tv";
        if (text.includes("usb")) return input ? "mic_external_on" : "speaker_group";
        return input ? "mic" : "speaker";
    }

    // --- Pestañas: Output / Input ------------------------------------------------------------------------
    SecondaryTabBar {
        id: tabBar
        currentIndex: page.tab
        onCurrentIndexChanged: page.tab = currentIndex
        SecondaryTabButton {
            buttonIcon: "volume_up"
            buttonText: Translation.tr("Output")
        }
        SecondaryTabButton {
            buttonIcon: "mic"
            buttonText: Translation.tr("Input")
        }
    }

    ColumnLayout {
        id: outputTab
        visible: page.tab === 0
        Layout.fillWidth: true
        spacing: 30

        // --- Salida -----------------------------------------------------------------------------------------
        ContentSection {
            icon: "volume_up"
            title: Translation.tr("Output")

            CurrentDeviceCard {
                node: Audio.sink
                input: false
            }

            ContentSubsectionLabel {
                visible: page.others(Audio.outputDevices, page.switching ? null : Audio.sink).length > 0
                text: Translation.tr("Play sound on another device")
            }
            Repeater {
                model: page.others(Audio.outputDevices, page.switching ? null : Audio.sink)
                    .filter(d => !page.switching || String(d.properties?.["device.id"] ?? "") !== page.switching.deviceId)
                delegate: DeviceCard {
                    input: false
                }
            }
        }

        // --- Ecualizador -------------------------------------------------------------------------------------
        ContentSection {
            id: eqSection
            icon: "equalizer"
            title: Translation.tr("Equalizer")

            ConfigSwitch {
                buttonIcon: "graphic_eq"
                text: page.eqToggling ? Translation.tr("Turning on…") : Translation.tr("Equalizer for the output device")
                checked: page.eq.enabled
                enabled: !page.eqToggling
                onCheckedChanged: if (checked !== page.eq.enabled) page.toggleEq(checked)
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: eqColumn.implicitHeight + 28
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer2
                opacity: page.eq.enabled ? 1 : 0.55
                Behavior on opacity {
                    NumberAnimation { duration: 200 }
                }

                ColumnLayout {
                    id: eqColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 14
                    }
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        StyledText {
                            Layout.fillWidth: true
                            text: page.eq.enabled ? Translation.tr("Drag a band, or pick a preset") : Translation.tr("Off: sound plays unchanged (changes are kept for later)")
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            text: page.eqPreset === "Custom" ? Translation.tr("Custom") : page.eqPreset
                            font.weight: Font.Medium
                            color: Appearance.colors.colPrimary
                        }
                    }

                    EqGraph {
                        Layout.fillWidth: true
                        implicitHeight: 210
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 6
                        rowSpacing: 6
                        Repeater {
                            model: Object.keys(page.eq.presets ?? {})
                            delegate: RippleButton {
                                required property string modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                implicitHeight: 36
                                buttonRadius: Appearance.rounding.small
                                toggled: page.eqPreset === modelData
                                colBackground: Appearance.colors.colLayer1
                                onClicked: page.setEqPreset(modelData)
                                contentItem: StyledText {
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: parent.modelData
                                    color: parent.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- Apps que suenan ---------------------------------------------------------------------------------
        ContentSection {
            icon: "tune"
            title: Translation.tr("Volume mixer")

            Repeater {
                model: Audio.outputAppNodes
                delegate: AppVolumeRow {}
            }
            StyledText {
                visible: Audio.outputAppNodes.length === 0
                color: Appearance.colors.colSubtext
                text: Translation.tr("No apps are playing sound")
            }
        }
    }

    ColumnLayout {
        id: inputTab
        visible: page.tab === 1
        Layout.fillWidth: true
        spacing: 30

        // --- Entrada ----------------------------------------------------------------------------------------
        ContentSection {
            icon: "mic"
            title: Translation.tr("Input")

            CurrentDeviceCard {
                node: Audio.source
                input: true
            }

            ContentSubsectionLabel {
                visible: page.others(Audio.inputDevices, page.switching ? null : Audio.source).length > 0
                text: Translation.tr("Use another microphone")
            }
            Repeater {
                model: page.others(Audio.inputDevices, page.switching ? null : Audio.source)
                    .filter(d => !page.switching || String(d.properties?.["device.id"] ?? "") !== page.switching.deviceId)
                delegate: DeviceCard {
                    input: true
                }
            }
        }

        // --- Apps que graban ---------------------------------------------------------------------------------
        ContentSection {
            icon: "tune"
            title: Translation.tr("Apps using the microphone")

            Repeater {
                model: Audio.inputAppNodes
                delegate: AppVolumeRow {}
            }
            StyledText {
                visible: Audio.inputAppNodes.length === 0
                color: Appearance.colors.colSubtext
                text: Translation.tr("No apps are using the microphone")
            }
        }
    }

    // --- Componentes -------------------------------------------------------------------------------------

    // Las 10 bandas: barras verticales que se llenan desde 0 dB, con la curva que las une (como un EQ
    // de celular). Se arrastra cada una; ±12 dB.
    component EqGraph: Item {
        id: graph
        readonly property real labelsHeight: 22
        readonly property real dbWidth: 34
        readonly property real plotTop: 10
        readonly property real plotHeight: height - labelsHeight - plotTop - 10
        readonly property real columnWidth: (width - dbWidth) / page.eq.freqs.length
        readonly property real limit: page.eq.limit ?? 12

        function xOf(index) { return graph.dbWidth + graph.columnWidth * (index + 0.5); }
        function yOf(gain) { return graph.plotTop + graph.plotHeight * (1 - (gain + graph.limit) / (2 * graph.limit)); }

        // Escala en dB y línea de 0 dB
        Repeater {
            model: [graph.limit, 0, -graph.limit]
            delegate: StyledText {
                required property real modelData
                x: 0
                y: graph.yOf(modelData) - height / 2
                text: modelData > 0 ? `+${modelData}` : `${modelData}`
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtext
            }
        }
        Rectangle {
            x: graph.dbWidth
            y: graph.yOf(0)
            width: graph.width - graph.dbWidth
            height: 1
            color: Appearance.colors.colOutlineVariant
        }

        Repeater {
            model: page.eq.freqs
            delegate: Item {
                id: band
                required property int index
                required property int modelData
                readonly property real gain: page.eqGains[index] ?? 0
                x: graph.xOf(index) - width / 2
                width: graph.columnWidth
                height: graph.height

                // Pista y relleno desde 0 dB
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: graph.plotTop
                    width: 6
                    height: graph.plotHeight
                    radius: 3
                    color: Appearance.colors.colSecondaryContainer
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.min(graph.yOf(band.gain), graph.yOf(0))
                    width: 6
                    height: Math.abs(graph.yOf(band.gain) - graph.yOf(0))
                    radius: 3
                    color: Appearance.colors.colPrimary
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: graph.yOf(band.gain) - height / 2
                    width: bandMouse.pressed ? 20 : 16
                    height: width
                    radius: width / 2
                    color: Appearance.colors.colPrimary
                    border.width: 3
                    border.color: Appearance.colors.colLayer2
                    Behavior on width {
                        NumberAnimation { duration: 120 }
                    }
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: page.freqLabel(band.modelData)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                // Valor mientras se arrastra
                StyledText {
                    visible: bandMouse.pressed
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: graph.yOf(band.gain) - 30
                    text: `${band.gain > 0 ? "+" : ""}${band.gain} dB`
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colOnLayer2
                }
                MouseArea {
                    id: bandMouse
                    anchors.fill: parent
                    anchors.bottomMargin: graph.labelsHeight
                    cursorShape: Qt.SizeVerCursor
                    function update(y) {
                        const ratio = 1 - (y - graph.plotTop) / graph.plotHeight;
                        page.setEqGain(band.index, Math.max(-graph.limit, Math.min(graph.limit, ratio * 2 * graph.limit - graph.limit)));
                    }
                    onPressed: mouse => update(mouse.y)
                    onPositionChanged: mouse => { if (pressed) update(mouse.y); }
                    onDoubleClicked: page.setEqGain(band.index, 0)
                }
            }
        }

        // Curva que une las bandas
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.4)
                strokeWidth: 2.5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathPolyline {
                    path: page.eq.freqs.map((f, i) => Qt.point(graph.xOf(i), graph.yOf(page.eqGains[i] ?? 0)))
                }
            }
        }
    }

    // El dispositivo en uso: nombre, volumen, prueba de micrófono (entrada) y, si es Bluetooth, sus modos.
    component CurrentDeviceCard: Rectangle {
        id: current
        property var node
        property bool input
        readonly property bool frozen: !!page.switching && page.switching.input === input
        readonly property var btCard: frozen ? page.switching.card : page.cardOf(node)

        visible: !!node || frozen
        Layout.fillWidth: true
        implicitHeight: currentColumn.implicitHeight + 28
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer2

        ColumnLayout {
            id: currentColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 14
            }
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                Rectangle {
                    implicitWidth: 44
                    implicitHeight: 44
                    radius: 22
                    color: Appearance.colors.colPrimaryContainer
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: current.frozen ? page.switching.icon : page.deviceIcon(current.node, current.input)
                        fill: 1
                        iconSize: Appearance.font.pixelSize.huge
                        color: Appearance.colors.colOnPrimaryContainer
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: current.frozen ? page.switching.name : current.node ? Audio.friendlyDeviceName(current.node) : ""
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: current.frozen ? Translation.tr("Changing mode…")
                            : current.input ? Translation.tr("In use for speaking and recording") : Translation.tr("Sound plays here")
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            VolumeRow {
                visible: !!current.node && !current.frozen
                node: current.node
                input: current.input
            }

            // Probar el micrófono: la barra se mueve al hablar.
            RowLayout {
                visible: current.input && !current.frozen
                Layout.fillWidth: true
                spacing: 12
                MaterialSymbol {
                    text: "graphic_eq"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    text: Translation.tr("Test your microphone")
                    color: Appearance.colors.colSubtext
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    radius: 4
                    color: Appearance.colors.colSecondaryContainer
                    Rectangle {
                        readonly property real level: {
                            let max = 0;
                            for (const p of micPeak.peaks) max = Math.max(max, p);
                            return Audio.source?.audio?.muted ? 0 : Math.min(1, Math.sqrt(max));
                        }
                        width: parent.width * level
                        height: parent.height
                        radius: 4
                        color: Appearance.colors.colPrimary
                        Behavior on width {
                            NumberAnimation { duration: 80 }
                        }
                    }
                }
            }

            // Modos del auricular Bluetooth: música en alta calidad o auricular con micrófono.
            ColumnLayout {
                visible: !!current.btCard
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 2
                StyledText {
                    text: Translation.tr("Headset mode")
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer2
                }
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    text: Translation.tr("Bluetooth can't send high quality sound and use the headset microphone at the same time. Apps that need the microphone (calls) switch to headset mode on their own.")
                }
                Repeater {
                    model: current.btCard?.modes ?? []
                    delegate: ModeRow {
                        card: current.btCard
                        node: current.node
                        input: current.input
                    }
                }
            }
        }
    }

    component ModeRow: RippleButton {
        id: mode
        required property var modelData
        property var card
        property var node
        property bool input
        readonly property bool selected: page.switchingMode ? page.switchingMode === modelData.name : card?.active === modelData.name
        Layout.fillWidth: true
        implicitHeight: modeRow.implicitHeight + 14
        buttonRadius: Appearance.rounding.small
        colBackground: selected ? Appearance.colors.colSecondaryContainer : "transparent"
        colBackgroundHover: Appearance.colors.colLayer2Hover
        enabled: page.switchingMode === ""
        onClicked: if (!selected) page.setMode(card, modelData.name, node, input)

        contentItem: RowLayout {
            id: modeRow
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 8
                rightMargin: 8
            }
            spacing: 12
            SpinningMaterialSymbol {
                text: page.switchingMode === mode.modelData.name ? "progress_activity"
                    : mode.selected ? "radio_button_checked" : "radio_button_unchecked"
                spinning: page.switchingMode === mode.modelData.name
                iconSize: Appearance.font.pixelSize.larger
                color: mode.selected ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    StyledText {
                        text: mode.modelData.label
                        color: Appearance.colors.colOnLayer2
                    }
                    MaterialSymbol {
                        visible: mode.modelData.mic
                        text: "mic"
                        iconSize: Appearance.font.pixelSize.normal
                        color: Appearance.colors.colSubtext
                    }
                    Rectangle {
                        visible: mode.modelData.recommended
                        implicitWidth: recommendedText.implicitWidth + 12
                        implicitHeight: recommendedText.implicitHeight + 4
                        radius: height / 2
                        color: Appearance.colors.colPrimaryContainer
                        StyledText {
                            id: recommendedText
                            anchors.centerIn: parent
                            text: mode.modelData.mic ? Translation.tr("Best for calls") : Translation.tr("Best sound")
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: mode.modelData.detail
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    // Tarjeta de un dispositivo: tocarla lo vuelve el predeterminado (la marca ✓ lo indica).
    component DeviceCard: RippleButton {
        id: card
        required property var modelData
        required property bool input
        readonly property var node: modelData
        readonly property bool current: input ? Audio.source === node : Audio.sink === node

        Layout.fillWidth: true
        implicitHeight: cardRow.implicitHeight + 20
        buttonRadius: Appearance.rounding.normal
        colBackground: current ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer2
        colBackgroundHover: current ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colLayer2Hover
        onClicked: input ? Audio.setDefaultSource(node) : Audio.setDefaultSink(node)

        contentItem: RowLayout {
            id: cardRow
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 14
                rightMargin: 14
            }
            spacing: 14
            MaterialSymbol {
                text: page.deviceIcon(card.node, card.input)
                fill: card.current ? 1 : 0
                iconSize: Appearance.font.pixelSize.huge
                color: card.current ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Audio.friendlyDeviceName(card.node)
                    font.weight: card.current ? Font.Medium : Font.Normal
                    color: card.current ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer2
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    visible: text !== "" && text !== Audio.friendlyDeviceName(card.node)
                    text: card.node?.properties?.["device.description"] ?? card.node?.description ?? ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: card.current ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                    opacity: 0.8
                }
            }
            MaterialSymbol {
                visible: card.current
                text: "check_circle"
                fill: 1
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnPrimaryContainer
            }
        }
    }

    // Una app que reproduce o graba: su ícono, nombre, lo que suena, silencio y volumen propio.
    component AppVolumeRow: RowLayout {
        id: appRow
        required property var modelData
        readonly property var node: modelData
        readonly property bool muted: node?.audio?.muted ?? false
        Layout.fillWidth: true
        spacing: 12

        RippleButton {
            implicitWidth: 40
            implicitHeight: 40
            buttonRadius: Appearance.rounding.full
            onClicked: appRow.node.audio.muted = !appRow.muted
            contentItem: Item {
                IconImage {
                    anchors.centerIn: parent
                    visible: !appRow.muted
                    implicitSize: 28
                    source: {
                        const icon = AppSearch.guessIcon(appRow.node?.properties?.["application.icon-name"]
                            || appRow.node?.properties?.["application.name"] || "");
                        return Quickshell.iconPath(icon, "audio-x-generic");
                    }
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: appRow.muted
                    text: appRow.node?.isSink ? "volume_off" : "mic_off"
                    iconSize: Appearance.font.pixelSize.huge
                    color: Appearance.colors.colError
                }
            }
            StyledToolTip {
                text: appRow.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: -4
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
                text: {
                    const app = Audio.appNodeDisplayName(appRow.node);
                    const media = appRow.node?.properties?.["media.name"];
                    return media ? `${app} · ${media}` : app;
                }
            }
            StyledSlider {
                Layout.fillWidth: true
                from: 0
                to: 1
                value: appRow.node?.audio?.volume ?? 0
                onMoved: appRow.node.audio.volume = value
                configuration: StyledSlider.Configuration.S
            }
        }
        StyledText {
            Layout.minimumWidth: 44
            horizontalAlignment: Text.AlignRight
            text: `${Math.round((appRow.node?.audio?.volume ?? 0) * 100)}%`
            color: Appearance.colors.colOnLayer1
        }
    }

    // Volumen del dispositivo predeterminado: botón de silencio, slider y porcentaje.
    component VolumeRow: RowLayout {
        id: volumeRow
        property var node
        property bool input
        visible: !!node
        Layout.fillWidth: true
        Layout.topMargin: 6
        spacing: 10

        RippleButton {
            implicitWidth: 40
            implicitHeight: 40
            buttonRadius: Appearance.rounding.full
            onClicked: if (volumeRow.node) volumeRow.node.audio.muted = !volumeRow.node.audio.muted
            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                readonly property bool muted: volumeRow.node?.audio?.muted ?? false
                text: volumeRow.input ? (muted ? "mic_off" : "mic") : (muted ? "volume_off" : "volume_up")
                iconSize: Appearance.font.pixelSize.huge
                color: muted ? Appearance.colors.colError : Appearance.colors.colOnLayer1
            }
            StyledToolTip {
                text: (volumeRow.node?.audio?.muted ?? false) ? Translation.tr("Unmute") : Translation.tr("Mute")
            }
        }
        StyledSlider {
            Layout.fillWidth: true
            from: 0
            to: 1
            value: volumeRow.node?.audio?.volume ?? 0
            onMoved: if (volumeRow.node) volumeRow.node.audio.volume = value
            configuration: StyledSlider.Configuration.M
        }
        StyledText {
            Layout.minimumWidth: 44
            horizontalAlignment: Text.AlignRight
            text: `${Math.round((volumeRow.node?.audio?.volume ?? 0) * 100)}%`
            color: Appearance.colors.colOnLayer1
        }
    }
}
