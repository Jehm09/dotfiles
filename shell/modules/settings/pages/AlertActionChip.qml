pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets

// Acción de un nivel de Temperature alerts; al pasar el mouse muestra × y un clic la quita.
Rectangle {
    id: ac
    property string action
    property var info_: ({})       // acción → [ícono, nombre, peligrosa]
    signal clicked()
    readonly property var info: info_[action] ?? ["add", action, false]
    readonly property bool danger: info[2]
    height: Theme.s(24); width: acRow.implicitWidth + Theme.s(16); radius: height / 2
    color: danger ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.16) : Theme.layer3
    Row {
        id: acRow
        anchors.centerIn: parent; spacing: Theme.s(5)
        Icon { text: acHover.hovered ? "close" : ac.info[0]; size: Theme.s(14); color: ac.danger ? Theme.error : Theme.text; anchors.verticalCenter: parent.verticalCenter }
        Label { text: ac.info[1]; color: ac.danger ? Theme.error : Theme.text; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
    }
    HoverHandler { id: acHover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: ac.clicked() }
}
