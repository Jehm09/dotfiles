pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Volume of each app that is playing something.
ListView {
    id: mixer
    clip: true
    spacing: Theme.s(4)
    model: Audio.streams
    delegate: Item {
        id: row
        required property var modelData
        width: mixer.width
        height: Theme.s(40)
        AppIcon {
            id: ic
            anchors.verticalCenter: parent.verticalCenter
            size: Theme.s(22)
            source: AppIcons.forApp(Audio.streamIcon(row.modelData))
            fallback: "music_note"
        }
        Label {
            id: nm
            anchors { left: ic.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            width: Theme.s(80)
            text: Audio.streamName(row.modelData)
        }
        Slider {
            anchors { left: nm.right; leftMargin: Theme.s(8); right: val.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            value: row.modelData.audio?.volume ?? 0
            wheel: true
            onMoved: v => { if (row.modelData.audio) row.modelData.audio.volume = v; }
        }
        Label { id: val; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: Theme.s(30); horizontalAlignment: Text.AlignRight; text: Math.round((row.modelData.audio?.volume ?? 0) * 100); color: Theme.textDim }
    }
    Label { anchors.centerIn: parent; visible: mixer.count === 0; text: "No apps playing audio"; color: Theme.outline }
}
