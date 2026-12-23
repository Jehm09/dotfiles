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
    // contentY desde el que cada sección pasa a ser la actual (su título cruza el primer tercio). Las del final
    // nunca llegan a cruzarlo: esos umbrales se comprimen en la última pantalla de scroll, así el índice
    // las recorre una a una en vez de saltar de golpe a la última
    readonly property var sectionStops: {
        const maxY = contentHeight - height, raw = sections.map(s => s.y + column.y - height * 0.3);
        const last = raw[raw.length - 1];
        if (maxY <= 0 || !(last > maxY)) return raw;
        const from = Math.max(0, maxY - height), k = (maxY - from) / (last - from);
        return raw.map(v => v > from ? from + (v - from) * k : v);
    }
    // Elegida en "On this page": se mantiene marcada hasta que el usuario vuelva a desplazar la página
    property Item pickedSection: null
    readonly property Item currentSection: {
        if (sections.length === 0) return null;
        if (pickedSection && sections.includes(pickedSection)) return pickedSection;
        let cur = sections[0];
        sectionStops.forEach((t, i) => { if (t <= contentY + 1) cur = sections[i]; });
        return cur;
    }
    // Las del final que no pueden subir arriba van a su umbral: cada una deja la página en un punto distinto
    function scrollTo(section) {
        pickedSection = section;
        const maxY = Math.max(0, contentHeight - height), top = section.y + column.y - Theme.s(16);
        scrollAnim.to = Math.max(0, top < maxY ? top : Math.min(maxY, sectionStops[sections.indexOf(section)] ?? maxY));
        scrollAnim.restart();
    }
    // Buscador: lleva a la fila con ese label (o a la sección / grupo con ese título) y la resalta un momento.
    // Hay partes que se arman tarde (Startup lee sus datos al abrir la página): si aún no está se reintenta, y
    // mientras dura el resaltado se reacomoda si la página cambia de alto
    property var revealReq: null
    property Item revealTarget: null
    function reveal(label, section) {
        revealReq = { label: label, section: section };
        revealTarget = null;
        revealRetry.left = 20;
        return revealNow();
    }
    function revealNow() {
        const find = (item, test) => {
            for (const c of item.children) {
                if (!c.visible) continue;
                if (test(c)) return c;
                const r = find(c, test);
                if (r) return r;
            }
            return null;
        };
        const { label, section } = revealReq;
        const target = (label && find(column, c => c.label === label && c.description !== undefined && c.divider !== undefined))
            || (section && find(column, c => c.isSection && c.title === section))
            || (section && find(column, c => c.isHeading && c.text === section));
        if (!target) {
            if (revealRetry.left-- > 0) revealRetry.restart();
            return false;
        }
        revealTarget = target;
        placeReveal();
        flashAnim.restart();
        return true;
    }
    // Un título de grupo marca el grupo entero: él y lo que sigue hasta el próximo título
    function placeReveal() {
        const t = revealTarget;
        if (!t) return;
        const p = t.mapToItem(root.contentItem, 0, 0);
        let left = p.x, right = p.x + t.width, bottom = p.y + t.height;
        if (t.isHeading) {
            const sib = [...t.parent.children];
            for (let i = sib.indexOf(t) + 1; i < sib.length && !sib[i].isHeading; i++) {
                const s = sib[i];
                if (!s.visible || s.height <= 0) continue;
                const q = s.mapToItem(root.contentItem, 0, 0);
                left = Math.min(left, q.x); right = Math.max(right, q.x + s.width); bottom = Math.max(bottom, q.y + s.height);
            }
        }
        const row = !t.isSection && !t.isHeading;
        const pad = row ? 0 : Theme.s(6);
        flash.x = left - (row ? Theme.s(8) : Theme.s(6));
        flash.y = p.y - pad;
        flash.width = right - left + (row ? Theme.s(16) : Theme.s(12));
        flash.height = bottom - p.y + 2 * pad;
        // Una fila queda a un tercio de la ventana; un grupo o sección, arriba (así se ve entero si cabe)
        scrollAnim.to = Math.max(0, Math.min(row ? p.y - height * 0.3 : p.y - Theme.s(24), contentHeight - height));
        scrollAnim.restart();
    }
    Timer { id: revealRetry; property int left: 0; interval: 150; onTriggered: root.revealNow() }
    onContentHeightChanged: if (flashAnim.running) placeReveal()
    onHeightChanged: if (flashAnim.running) placeReveal()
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
    onMovementStarted: { scrollAnim.stop(); pickedSection = null; revealTarget = null; revealRetry.stop(); }
    clip: true
    Anim { id: scrollAnim; target: root; property: "contentY"; duration: 350 }

    // Ancho a la derecha que tapa "On this page": la página llega hasta el borde (así la rueda sobre ese índice
    // desplaza la página y no el riel de la izquierda) pero su contenido no se mete debajo
    property real reservedRight: 0
    // La columna va centrada en el espacio disponible (con la ventana grande no queda pegada a la izquierda)
    readonly property real columnX: Math.max(Theme.s(32), (width - reservedRight - column.width) / 2)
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
        width: Math.min(root.width - root.reservedRight - Theme.s(64), Theme.s(900))
        spacing: Theme.s(24)
    }
}
