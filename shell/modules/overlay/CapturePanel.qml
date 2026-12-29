pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Screenshots and recording: region or whole screen, audio for all recordings and the folder.
// While recording, the time and a stop button instead of the buttons.
Column {
    id: root
    property bool inPiece: false
    spacing: Theme.s(8)
    readonly property string audio: IiConfig.data?.screenRecord?.audio ?? "system"

    PanelHeader {
        panel: "recorder"; title: "Capture"; inPiece: root.inPiece
        BarButton { tooltip: "Open the recordings folder"; onClicked: Capture.run("folder")
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "folder_open"; color: Theme.textDim } }
    }
    BarButton {
        visible: Recorder.recording
        width: parent.width; implicitHeight: Theme.s(56)
        baseColor: Theme.error
        onClicked: Recorder.stop()
        Icon { text: "stop_circle"; fill: true; size: Theme.s(20); color: Theme.textOnError; anchors.verticalCenter: parent.verticalCenter }
        Label { text: "Stop recording"; color: Theme.textOnError; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
        Label { text: Capture.time; color: Theme.textOnError; anchors.verticalCenter: parent.verticalCenter }
    }
    Row {
        visible: !Recorder.recording
        width: parent.width
        spacing: Theme.s(6)
        Repeater {
            model: [
                { icon: "screenshot_region", label: "Region", tip: "Screenshot of a region, copied", act: "shotRegion" },
                { icon: "photo_camera", label: "Screen", tip: "Screenshot of everything, copied", act: "shot" },
                { icon: "screen_record", label: "Rec region", tip: "Record a region", act: "recordRegion" },
                { icon: "capture", label: "Rec screen", tip: "Record the whole screen", act: "record" }
            ]
            BarButton {
                id: big
                required property var modelData
                width: (root.width - Theme.s(18)) / 4; implicitHeight: Theme.s(56)
                baseColor: Theme.layer3
                tooltip: modelData.tip
                onClicked: Capture.run(modelData.act)
                Column {
                    spacing: Theme.s(4)
                    Icon { anchors.horizontalCenter: parent.horizontalCenter; text: big.modelData.icon; size: Theme.s(20) }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: big.modelData.label; font.pixelSize: Theme.s(11) }
                }
            }
        }
    }
    Label { text: "Recording audio"; topPadding: Theme.s(2); color: Theme.textDim; font.pixelSize: Theme.s(12) }
    // For all recordings (buttons and shortcuts); not changed mid-recording
    Segmented {
        width: parent.width
        fill: true
        enabled: !Recorder.recording
        opacity: enabled ? 1 : 0.5
        options: [{ value: "none", label: "None" }, { value: "system", label: "PC" }, { value: "mic", label: "Mic" }, { value: "both", label: "PC + Mic" }]
        value: root.audio
        onPicked: v => IiConfig.write(".screenRecord.audio", v)
    }
}
