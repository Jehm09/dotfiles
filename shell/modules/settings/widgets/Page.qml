import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Settings page: title, description and sections in a scrolling column.
// `sections` feeds the "On this page" index on the right.
Flickable {
    id: root
    property string title
    property string description
    // Sub-page: "← Parent › Title" on top; clicking the arrow or the parent goes back (same as Alt+←)
    property string parentKey
    property string parentTitle
    default property alias content: column.data
    // Controls right of the title (e.g. System monitor's range and pause)
    property alias headerActions: headActions.data
    property alias titleLead: titleLeadSlot.data
    readonly property var sections: { column.children.length; return [...column.children].filter(c => (c.isSection || c.isHeading) && c.visible).sort((a, b) => a.y - b.y); }
    // contentY from which each section becomes the current one (its title crosses the first third). The last
    // ones never cross it: those thresholds are squeezed into the last screen of scrolling, so the index
    // walks through them one by one instead of jumping straight to the last
    readonly property var sectionStops: {
        const maxY = contentHeight - height, raw = sections.map(s => s.y + column.y - height * 0.3);
        const last = raw[raw.length - 1];
        if (maxY <= 0 || !(last > maxY)) return raw;
        const from = Math.max(0, maxY - height), k = (maxY - from) / (last - from);
        return raw.map(v => v > from ? from + (v - from) * k : v);
    }
    // Picked in "On this page": stays marked until the user scrolls the page again
    property Item pickedSection: null
    readonly property Item currentSection: {
        if (sections.length === 0) return null;
        if (pickedSection && sections.includes(pickedSection)) return pickedSection;
        let cur = sections[0];
        sectionStops.forEach((t, i) => { if (t <= contentY + 1) cur = sections[i]; });
        return cur;
    }
    // The last ones that can't reach the top go to their threshold: each leaves the page at a different point
    function scrollTo(section) {
        pickedSection = section;
        const maxY = Math.max(0, contentHeight - height), top = section.y + column.y - Theme.s(16);
        scrollAnim.to = Math.max(0, top < maxY ? top : Math.min(maxY, sectionStops[sections.indexOf(section)] ?? maxY));
        scrollAnim.restart();
    }
    // Search: goes to the row with that label (or the section / group with that title) and highlights it for a moment.
    // Some parts are built late (Startup reads its data when the page opens): if it's not there yet it retries, and
    // while the highlight lasts it readjusts if the page changes height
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
    // A group title marks the whole group: itself and what follows until the next title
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
        // A row lands a third down the window; a group or section, at the top (so it's fully visible if it fits)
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
    // Like end-4's Settings: Flickable's native wheel (with inertia that speeds up while you keep
    // spinning) and a high speed cap. No Behavior on contentY: it makes it slow.
    boundsBehavior: Flickable.StopAtBounds
    maximumFlickVelocity: Theme.s(3500)
    onMovementStarted: { scrollAnim.stop(); pickedSection = null; revealTarget = null; revealRetry.stop(); }
    clip: true
    Anim { id: scrollAnim; target: root; property: "contentY"; duration: Theme.ms(350) }

    // Width on the right covered by "On this page": the page reaches the edge (so the wheel over that index
    // scrolls the page and not the left rail) but its content doesn't go under it
    property real reservedRight: 0
    // The column is centered in the available space (with a large window it doesn't stick to the left)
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
            // Icon next to the title (e.g. the app's in Notifications → an app)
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
