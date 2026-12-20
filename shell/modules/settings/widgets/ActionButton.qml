import QtQuick
import qs.common
import qs.common.widgets

// Botón con ícono y texto para acciones de una fila (Conectar, Olvidar…). `primary` lo resalta y
// `spinning` cambia el ícono por un Spinner mientras la acción corre.
BarButton {
    id: root
    property string icon
    property string text
    property bool spinning: false
    property bool primary: false
    implicitHeight: Theme.s(30)
    padding: Theme.s(text !== "" ? 12 : 7)
    // Principal: color de acento (como Update); el resto, botón neutro
    baseColor: primary ? Theme.primary : Theme.layer2
    opacity: enabled ? 1 : 0.5
    Behavior on opacity { NumberAnimation { duration: 150 } }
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
