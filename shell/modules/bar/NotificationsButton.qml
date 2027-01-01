import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Bell, highlighted with the number of notifications that arrived since it was last opened. Opens the controls, with the notifications below.
BarButton {
    id: root
    active: GlobalState.panel === "controls" && !has
    opensPanel: true
    onClicked: GlobalState.togglePanel("controls", root)
    readonly property bool has: Notifs.unread > 0
    baseColor: has ? Theme.primaryContainer : "transparent"
    padding: Theme.s(7)
    spacing: Theme.s(5)
    Icon { text: root.has ? "notifications_unread" : "notifications"; fill: root.has; size: Theme.s(16); color: root.has ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter }
    Label { visible: root.has; text: Notifs.unread; color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }

    // Short bounce when a new one arrives
    property int lastCount: 0
    Connections {
        target: Notifs
        function onUnreadChanged() { if (Notifs.unread > root.lastCount) bump.restart(); root.lastCount = Notifs.unread; }
    }
    SequentialAnimation {
        id: bump
        Anim { target: root; property: "scale"; to: 1.12; duration: Theme.ms(120) }
        Anim { target: root; property: "scale"; to: 1; duration: Theme.ms(280) }
    }
}
