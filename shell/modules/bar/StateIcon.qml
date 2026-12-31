import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// State icon of the bar that opens its own panel; marked while it's open.
BarButton {
    id: root
    property string panel
    property string icon
    property color tint: Theme.text
    implicitWidth: Theme.s(28)
    active: GlobalState.panel === panel
    opensPanel: true
    onClicked: GlobalState.togglePanel(panel, root)
    Icon { text: root.icon; color: root.active ? Theme.primary : root.tint; size: Theme.s(17) }
}
