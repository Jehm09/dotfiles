pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Capturas y grabación: región o pantalla entera, el audio de todas las grabaciones y la carpeta.
// Grabando, en vez de los botones, el tiempo y uno para detener.
OverlayWidget {
    id: root
    widgetId: "recorder"
    minWidth: column.implicitWidth + Theme.s(24)
    minHeight: column.implicitHeight + Theme.s(24)

    readonly property string audio: IiConfig.data?.screenRecord?.audio ?? "system"
    readonly property string savePath: IiConfig.data?.screenRecord?.savePath || Paths.home + "/Videos"

    // Primero se cierra el overlay, para que no salga en la captura
    function run(action) {
        OverlayState.open = false;
        switch (action) {
        case "shotRegion": RegionTools.startAfterClose("copy"); break;
        case "recordRegion": RegionTools.startAfterClose("record"); break;
        case "shot": Quickshell.execDetached(["bash", "-c", "sleep 0.4; grim - | wl-copy"]); break;
        case "record": Quickshell.execDetached(["bash", "-c", 'sleep 0.4; exec "$1" --fullscreen', "_", Paths.scripts + "/videos/record.sh"]); break;
        case "folder": Qt.openUrlExternally("file://" + savePath); break;
        }
    }

    Column {
        id: column
        anchors.centerIn: parent
        spacing: Theme.s(12)

        BarButton {
            visible: Recorder.recording
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: Theme.s(56); padding: Theme.s(20)
            radius: height / 2
            baseColor: Theme.error
            onClicked: Recorder.stop()
            Icon { text: "stop_circle"; fill: true; size: Theme.s(26); color: Theme.textOnPrimary; anchors.verticalCenter: parent.verticalCenter }
            Label { text: "Stop recording"; color: Theme.textOnPrimary; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: Math.floor(Recorder.seconds / 60) + ":" + String(Recorder.seconds % 60).padStart(2, "0")
                color: Theme.textOnPrimary; opacity: 0.8
            }
        }

        Row {
            visible: !Recorder.recording
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.s(10)
            Repeater {
                model: [
                    { icon: "screenshot_region", tip: "Screenshot region", act: "shotRegion" },
                    { icon: "photo_camera", tip: "Screenshot (whole screen, copied)", act: "shot" },
                    { icon: "screen_record", tip: "Record region", act: "recordRegion" },
                    { icon: "capture", tip: "Record screen", act: "record" }
                ]
                delegate: BarButton {
                    id: big
                    required property var modelData
                    implicitWidth: Theme.s(60); implicitHeight: Theme.s(60)
                    radius: height / 2
                    baseColor: Theme.layer3
                    tooltip: modelData.tip
                    onClicked: root.run(big.modelData.act)
                    Icon { text: big.modelData.icon; size: Theme.s(26) }
                }
            }
        }

        // Audio de todas las grabaciones (botones y atajos); no se cambia en plena grabación
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.s(4)
            enabled: !Recorder.recording
            opacity: enabled ? 1 : 0.5
            Repeater {
                model: [{ value: "none", icon: "volume_off", label: "No audio" }, { value: "system", icon: "volume_up", label: "PC" },
                        { value: "mic", icon: "mic", label: "Mic" }, { value: "both", icon: "graphic_eq", label: "PC + Mic" }]
                delegate: BarButton {
                    id: chip
                    required property var modelData
                    readonly property bool selected: root.audio === modelData.value
                    implicitHeight: Theme.s(30); padding: Theme.s(10)
                    radius: height / 2
                    baseColor: selected ? Theme.primaryContainer : Theme.layer2
                    tooltip: "Audio for every recording"
                    onClicked: IiConfig.write(".screenRecord.audio", chip.modelData.value)
                    Icon { text: chip.modelData.icon; size: Theme.s(16); fill: chip.selected; color: chip.selected ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: chip.modelData.label; font.pixelSize: Theme.s(12); color: chip.selected ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }

        BarButton {
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: Theme.s(32); padding: Theme.s(12)
            radius: height / 2
            baseColor: Theme.layer2
            onClicked: root.run("folder")
            Icon { text: "video_library"; size: Theme.s(18); anchors.verticalCenter: parent.verticalCenter }
            Label { text: "Open recordings folder"; anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
