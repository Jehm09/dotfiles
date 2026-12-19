import QtQuick
import qs.common
import qs.common.widgets

// Página de Settings: título, descripción y secciones en una columna que se desplaza.
// `sections` alimenta el índice "On this page" de la derecha.
Flickable {
    id: root
    property string title
    property string description
    default property alias content: column.data
    // Controles a la derecha del título (p. ej. rango y pausa del System monitor)
    property alias headerActions: headActions.data
    readonly property var sections: { column.children.length; return [...column.children].filter(c => c.isSection && c.visible); }
    // Sección en pantalla: la última cuyo título pasó el primer tercio; al final de la página, la última
    readonly property Item currentSection: {
        if (sections.length === 0) return null;
        if (contentHeight > height && contentY >= contentHeight - height - 2) return sections[sections.length - 1];
        let cur = sections[0];
        for (const s of sections) if (s.y + column.y <= contentY + height * 0.3) cur = s;
        return cur;
    }
    function scrollTo(section) {
        scrollAnim.to = Math.max(0, Math.min(section.y + column.y - Theme.s(16), contentHeight - height));
        scrollAnim.restart();
    }
    contentHeight: column.y + column.implicitHeight + Theme.s(48)
    // Igual que el Settings de end-4: la rueda nativa de Flickable (con inercia que se acelera al seguir
    // girando) y tope de velocidad alto. Sin Behavior en contentY: lo vuelve lento.
    boundsBehavior: Flickable.StopAtBounds
    maximumFlickVelocity: Theme.s(3500)
    onMovementStarted: scrollAnim.stop()
    clip: true
    Anim { id: scrollAnim; target: root; property: "contentY"; duration: 350 }

    // La columna va centrada en el espacio disponible (con la ventana grande no queda pegada a la izquierda)
    readonly property real columnX: Math.max(Theme.s(32), (width - column.width) / 2)
    Column {
        id: head
        x: root.columnX; y: Theme.s(24)
        width: column.width
        spacing: Theme.s(6)
        Label { text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(28); font.weight: Font.DemiBold }
        Label { width: parent.width - (headActions.width > 0 ? headActions.width + Theme.s(16) : 0); text: root.description; visible: text !== ""; color: Theme.textDim; font.pixelSize: Theme.s(13.5); wrapMode: Text.WordWrap; elide: Text.ElideNone }
    }
    Row { id: headActions; anchors { right: head.right; bottom: head.bottom } spacing: Theme.s(8) }
    Column {
        id: column
        x: root.columnX
        anchors.top: head.bottom
        anchors.topMargin: Theme.s(22)
        width: Math.min(root.width - Theme.s(64), Theme.s(900))
        spacing: Theme.s(24)
    }
}
