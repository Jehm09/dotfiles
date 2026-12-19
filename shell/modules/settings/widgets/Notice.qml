import QtQuick
import qs.common
import qs.common.widgets

// Aviso dentro de una sección: ícono, texto y, opcional, un botón a la derecha (`action` + `acted`).
Rectangle {
    id: root
    property string icon: "info"
    property string text
    property string action: ""
    property color tone: Theme.primary
    signal acted()
    width: parent?.width ?? 0
    implicitHeight: Math.max(body.implicitHeight, button.implicitHeight) + Theme.s(20)
    radius: Theme.radiusControl
    color: Qt.rgba(tone.r, tone.g, tone.b, 0.1)
    border.width: 1
    border.color: Qt.rgba(tone.r, tone.g, tone.b, 0.25)

    Icon { id: ic; x: Theme.s(12); y: Theme.s(10); text: root.icon; size: Theme.s(19); color: root.tone }
    Label {
        id: body
        anchors { left: ic.right; leftMargin: Theme.s(10); right: button.left; rightMargin: Theme.s(10); top: parent.top; topMargin: Theme.s(10) }
        text: root.text
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        verticalAlignment: Text.AlignTop
        color: Theme.text
    }
    BarButton {
        id: button
        visible: root.action !== ""
        width: visible ? implicitWidth : 0
        anchors { right: parent.right; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
        implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
        onClicked: root.acted()
        Label { text: root.action }
    }
}
