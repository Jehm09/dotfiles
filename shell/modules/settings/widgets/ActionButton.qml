import QtQuick
import qs.common
import qs.common.widgets

// Button with icon and text for a row's actions (Connect, Forget…). `primary` highlights it and
// `spinning` swaps the icon for a Spinner while the action runs.
BarButton {
    id: root
    property string icon
    property string text
    property bool spinning: false
    property bool primary: false
    implicitHeight: Theme.s(30)
    padding: Theme.s(text !== "" ? 12 : 7)
    // Primary: accent color (like Update); the rest, a neutral button
    baseColor: primary ? Theme.primary : Theme.layer2
    opacity: enabled ? 1 : 0.5
    Behavior on opacity { NumberAnimation { duration: Theme.ms(150) } }
    Icon {
        visible: root.icon !== "" && !root.spinning
        text: root.icon
        size: Theme.s(16)
        color: root.primary ? Theme.textOnPrimary : Theme.text
        anchors.verticalCenter: parent.verticalCenter
    }
    Spinner {
        visible: root.spinning
        size: Theme.s(16)
        color: root.primary ? Theme.textOnPrimary : Theme.text
        anchors.verticalCenter: parent.verticalCenter
    }
    Label {
        visible: root.text !== ""
        text: root.text
        color: root.primary ? Theme.textOnPrimary : Theme.text
        anchors.verticalCenter: parent.verticalCenter
    }
}
