pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Sonido al estilo de Windows 11: elegir dónde suena (salida) y desde dónde se graba (entrada), el
 * volumen de cada uno, un medidor para probar el micrófono y el mezclador por app. Reemplaza a
 * pavucontrol-qt como "Details" del diálogo de volumen del sidebar.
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
        enabled: page.visible && !!Audio.source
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

    // --- Salida -----------------------------------------------------------------------------------------
    ContentSection {
        icon: "volume_up"
        title: Translation.tr("Output")

        ContentSubsectionLabel {
            text: Translation.tr("Choose where to play sound")
        }
        Repeater {
            model: Audio.outputDevices
            delegate: DeviceCard {
                input: false
            }
        }
        StyledText {
            visible: Audio.outputDevices.length === 0
            color: Appearance.colors.colSubtext
            text: Translation.tr("No output devices")
        }

        VolumeRow {
            node: Audio.sink
            input: false
        }
    }

    // --- Entrada ----------------------------------------------------------------------------------------
    ContentSection {
        icon: "mic"
        title: Translation.tr("Input")

        ContentSubsectionLabel {
            text: Translation.tr("Choose a device for speaking or recording")
        }
        Repeater {
            model: Audio.inputDevices
            delegate: DeviceCard {
                input: true
            }
        }
        StyledText {
            visible: Audio.inputDevices.length === 0
            color: Appearance.colors.colSubtext
            text: Translation.tr("No input devices")
        }

        VolumeRow {
            node: Audio.source
            input: true
        }

        // Probar el micrófono: la barra se mueve al hablar.
        RowLayout {
            visible: !!Audio.source
            Layout.fillWidth: true
            Layout.topMargin: 4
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
    }

    // --- Mezclador por app --------------------------------------------------------------------------------
    ContentSection {
        icon: "tune"
        title: Translation.tr("Volume mixer")

        ContentSubsectionLabel {
            text: Translation.tr("Apps")
        }
        Repeater {
            model: Audio.outputAppNodes
            delegate: AppVolumeRow {}
        }
        StyledText {
            visible: Audio.outputAppNodes.length === 0
            color: Appearance.colors.colSubtext
            text: Translation.tr("No apps are playing sound")
        }

        ContentSubsectionLabel {
            visible: Audio.inputAppNodes.length > 0
            text: Translation.tr("Apps using the microphone")
        }
        Repeater {
            model: Audio.inputAppNodes
            delegate: AppVolumeRow {}
        }
    }

    // --- Componentes -------------------------------------------------------------------------------------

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
