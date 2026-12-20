import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Página de Settings: título, descripción y secciones en una columna que se desplaza.
// `sections` alimenta el índice "On this page" de la derecha.
Flickable {
    id: root
    property string title
    property string description
    // Sub-página: arriba "← Padre › Título"; clic en la flecha o el padre vuelve (igual que Alt+←)
    property string parentKey
    property string parentTitle
    default property alias content: column.data
    // Controles a la derecha del título (p. ej. rango y pausa del System monitor)
    property alias headerActions: headActions.data
    property alias titleLead: titleLeadSlot.data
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
    // Buscador: lleva a la fila con ese label (o a la sección con ese título) y la resalta un momento
    function reveal(label, section) {
        const find = (item, test) => {
            for (const c of item.children) {
                if (!c.visible) continue;
                if (test(c)) return c;
                const r = find(c, test);
                if (r) return r;
            }
            return null;
        };
        const target = (label && find(column, c => c.label === label && c.description !== undefined && c.divider !== undefined))
            || (section && find(column, c => c.isSection && c.title === section));
        if (!target) return;
        const p = target.mapToItem(root.contentItem, 0, 0);
        scrollAnim.to = Math.max(0, Math.min(p.y - height * 0.3, contentHeight - height));
        scrollAnim.restart();
        const row = !target.isSection;
        flash.x = p.x - (row ? Theme.s(8) : Theme.s(6));
        flash.y = p.y - (row ? 0 : Theme.s(6));
        flash.width = target.width + (row ? Theme.s(16) : Theme.s(12));
        flash.height = target.height + (row ? 0 : Theme.s(12));
        flashAnim.restart();
    }
    Rectangle {
        id: flash
        parent: root.contentItem
        z: 50
        opacity: 0
        radius: Theme.radiusControl
        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.12)
        border.width: Theme.s(1.5); border.color: Theme.primary
        SequentialAnimation {
            id: flashAnim
            NumberAnimation { target: flash; property: "opacity"; to: 1; duration: 180 }
            PauseAnimation { duration: 1400 }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 700 }
        }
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
        Row {
            visible: root.parentKey !== ""
            spacing: Theme.s(6)
            bottomPadding: Theme.s(4)
            Rectangle {
                width: Theme.s(28); height: width; radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                color: backMouse.containsMouse ? Theme.layer2 : "transparent"
                Icon { anchors.centerIn: parent; text: "arrow_back"; size: Theme.s(18); color: Theme.text }
                MouseArea { id: backMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: GlobalState.settingsNavigate(root.parentKey) }
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: root.parentTitle; font.pixelSize: Theme.s(13)
                color: parentMouse.containsMouse ? Theme.primary : Theme.textDim
                MouseArea { id: parentMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: GlobalState.settingsNavigate(root.parentKey) }
            }
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "chevron_right"; size: Theme.s(16); color: Theme.textDim }
            Label { anchors.verticalCenter: parent.verticalCenter; text: root.title; font.pixelSize: Theme.s(13); color: Theme.text }
        }
        Row {
            spacing: Theme.s(12)
            // Ícono al lado del título (p. ej. el de la app en Notifications → una app)
            Item { id: titleLeadSlot; width: children[0]?.width ?? 0; height: children[0]?.height ?? 0; visible: children.length > 0; anchors.verticalCenter: parent.verticalCenter }
            Label { text: root.title; color: Theme.textHi; font.pixelSize: Theme.s(28); font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
        }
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
