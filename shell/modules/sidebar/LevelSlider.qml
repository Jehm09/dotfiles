import QtQuick
import qs.common
import qs.common.widgets

// Thick slider with everything inside: icon (mutes), name, value and an arrow to its details.
Rectangle {
    id: root
    property real value: 0            // 0–1
    property string icon
    property string label
    property bool muted: false
    signal moved(real value)
    signal muteToggled()
    signal menuRequested()

    implicitHeight: Theme.s(44)
    radius: Theme.radiusCard
    color: Theme.layer3
    readonly property real shown: Math.max(0, Math.min(1, value))
    property real eased: shown
    Behavior on eased { enabled: !mouse.pressed && !Theme.reduceMotion; Anim { duration: 300 } }

    Rectangle {
        // Never narrower than its own corners, or it would stick out of the track's
        width: root.eased > 0 ? Math.max(radius * 2, parent.width * root.eased) : 0
        height: parent.height
        radius: parent.radius
        color: root.muted ? Theme.layer4 : Theme.primaryContainer
        Behavior on color { ColorAnim {} }
    }
    Rectangle { anchors.fill: parent; radius: parent.radius; color: Theme.text; opacity: mouse.containsMouse ? 0.05 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } } }
    MouseArea {
        id: mouse
        anchors.fill: parent
        preventStealing: true
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        function update(x) { root.moved(Math.max(0, Math.min(1, x / width))); }
        onPressed: m => { if (m.button === Qt.RightButton) root.menuRequested(); else update(m.x); }
        onPositionChanged: m => { if (pressedButtons & Qt.LeftButton) update(m.x); }
    }
    WheelHandler { onWheel: ev => root.moved(Math.max(0, Math.min(1, root.value + (ev.angleDelta.y > 0 ? 0.05 : -0.05)))) }

    BarButton {
        id: muteBtn
        anchors { left: parent.left; leftMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
        implicitWidth: Theme.s(32); implicitHeight: Theme.s(32)
        tooltip: root.muted ? "Unmute" : "Mute"
        Icon { text: root.icon; color: root.muted ? Theme.error : Theme.textHi }
        onClicked: root.muteToggled()
    }
    Label {
        anchors { left: muteBtn.right; leftMargin: Theme.s(6); right: valueLabel.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
        text: root.label; color: Theme.textHi
    }
    Label {
        id: valueLabel
        anchors { right: menuBtn.left; rightMargin: Theme.s(4); verticalCenter: parent.verticalCenter }
        width: Theme.s(32); horizontalAlignment: Text.AlignRight
        text: Math.round(root.value * 100); color: Theme.textHi
    }
    BarButton {
        id: menuBtn
        anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
        implicitWidth: Theme.s(28); implicitHeight: Theme.s(32)
        tooltip: "Devices"
        Icon { text: "chevron_right"; size: Theme.s(18); color: Theme.text }
        onClicked: root.menuRequested()
    }
}
