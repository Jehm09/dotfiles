import QtQuick
import qs.common

// Contenedor clicable de la barra: capa de hover/pulsado y contenido en fila.
Rectangle {
    id: root
    default property alias content: row.data
    property alias spacing: row.spacing
    property int padding: Theme.s(6)
    property bool active: false
    property color baseColor: "transparent"
    readonly property alias hovered: mouse.containsMouse
    // Para contenido con zonas propias (píldoras de StatusIcons): el MouseArea de arriba se queda con clic y hover
    readonly property alias mouseX: mouse.mouseX
    readonly property alias mouseY: mouse.mouseY
    property string tooltip: ""
    signal clicked(var mouse)

    implicitWidth: Math.max(height, row.implicitWidth + padding * 2)
    implicitHeight: Theme.s(28)
    radius: Theme.radiusControl
    color: active ? Theme.layer3 : baseColor
    Behavior on color { ColorAnim { duration: Theme.durFast } }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: Theme.text
        opacity: mouse.pressed ? 0.12 : mouse.containsMouse ? 0.07 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.s(6)
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => root.clicked(m)
    }

    ToolTipLabel {
        text: root.tooltip
        shown: root.tooltip !== "" && mouse.containsMouse
    }
}
