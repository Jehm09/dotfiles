pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.modules.settings.widgets

// Fila de Setup de Lighting: ícono teñido según el estado, nombre y descripción, el estado en texto y el arreglo
// si hace falta.
Item {
    id: sr
    property string icon
    property string label
    property string description
    property string state_: ""          // ok | warn | off ("" = todavía sin datos)
    property string status
    property string action: ""
    property string actionIcon: "build"
    property bool divider: true
    signal acted()
    readonly property color tone: state_ === "ok" ? Theme.ok : state_ === "warn" ? Theme.warn : Theme.textDim
    width: parent?.width ?? 0
    implicitHeight: Math.max(Theme.s(56), srText.implicitHeight + Theme.s(20))
    Rectangle { visible: sr.divider; width: parent.width; height: 1; color: Theme.line }
    Rectangle {
        id: srIcon
        width: Theme.s(34); height: width; radius: Theme.s(9)
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.rgba(sr.tone.r, sr.tone.g, sr.tone.b, sr.state_ === "" || sr.state_ === "off" ? 0.08 : 0.14)
        Icon { anchors.centerIn: parent; text: sr.icon; size: Theme.s(18); color: sr.tone }
    }
    Column {
        id: srText
        anchors { left: srIcon.right; leftMargin: Theme.s(12); right: srRight.left; rightMargin: Theme.s(16); verticalCenter: parent.verticalCenter }
        spacing: Theme.s(2)
        Label { width: parent.width; text: sr.label; color: Theme.textHi; font.pixelSize: Theme.s(13.5) }
        Label { width: parent.width; text: sr.description; color: Theme.textDim; font.pixelSize: Theme.s(11.5); wrapMode: Text.WordWrap; elide: Text.ElideNone }
    }
    Row {
        id: srRight
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: Theme.s(10)
        Row {
            visible: sr.status !== ""
            spacing: Theme.s(5); anchors.verticalCenter: parent.verticalCenter
            Icon { text: sr.state_ === "ok" ? "check_circle" : sr.state_ === "warn" ? "error" : "pause_circle"; size: Theme.s(15); color: sr.tone; anchors.verticalCenter: parent.verticalCenter }
            Label { text: sr.status; color: sr.state_ === "off" ? Theme.textDim : sr.tone; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
        }
        ActionButton { visible: sr.action !== ""; anchors.verticalCenter: parent.verticalCenter; icon: sr.actionIcon; text: sr.action
            primary: sr.state_ === "warn"; onClicked: sr.acted() }
    }
}
