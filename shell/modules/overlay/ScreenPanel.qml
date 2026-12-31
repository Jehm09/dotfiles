pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// What shows on top of the game: crosshair, stats and image. Each one can stay with the bar closed.
Column {
    id: root
    property bool inPiece: false
    spacing: Theme.s(4)
    PanelHeader { title: "On screen" }
    Repeater {
        model: OverlayState.catalog.filter(p => p.loose)
        Item {
            id: line
            required property var modelData
            readonly property bool on: OverlayState.isOn(modelData.id)
            readonly property bool pinned: OverlayState.entry(modelData.id).pinned
            width: root.width; height: Theme.s(36)
            Icon { id: icon; anchors.verticalCenter: parent.verticalCenter; text: line.modelData.icon; size: Theme.s(19); color: line.on ? Theme.primary : Theme.textDim }
            Label {
                anchors { left: icon.right; leftMargin: Theme.s(10); right: controls.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                text: line.modelData.title; color: Theme.text
            }
            Row {
                id: controls
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(4)
                BarButton {
                    visible: line.on; anchors.verticalCenter: parent.verticalCenter
                    tooltip: "Center"
                    onClicked: OverlayState.requestCenter(line.modelData.id)
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: "recenter"; color: Theme.textDim }
                }
                BarButton {
                    visible: line.on; anchors.verticalCenter: parent.verticalCenter
                    tooltip: line.pinned ? "Stays while you play" : "Only while the bar is open"
                    onClicked: OverlayState.togglePinned(line.modelData.id)
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: "keep"; fill: line.pinned; color: line.pinned ? Theme.primary : Theme.textDim }
                }
                Switch { anchors.verticalCenter: parent.verticalCenter; checked: line.on; onToggled: OverlayState.toggle(line.modelData.id) }
            }
        }
    }
    Item {
        visible: OverlayState.isOn("floatingImage")
        width: parent.width; height: Theme.s(32)
        Label { id: sizeLabel; anchors.verticalCenter: parent.verticalCenter; text: "Image size"; color: Theme.textDim }
        // 10 %–200 %
        Slider {
            anchors { left: sizeLabel.right; leftMargin: Theme.s(14); right: sizeText.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            value: (Config.options.overlay.imageScale - 0.1) / 1.9
            wheel: true
            onMoved: v => Config.options.overlay.imageScale = Math.round((0.1 + v * 1.9) * 100) / 100
        }
        Label { id: sizeText; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Theme.s(38); horizontalAlignment: Text.AlignRight
            text: Math.round(Config.options.overlay.imageScale * 100) + "%"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
    }
}
