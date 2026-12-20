pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services

// Notas rápidas (el mismo notes.txt del overlay de end-4). Las líneas "- algo" tienen un botón para
// copiar ese texto.
OverlayWidget {
    id: root
    widgetId: "notes"
    showCenter: true
    minWidth: Theme.s(280)
    minHeight: Theme.s(180)
    defaultWidth: Theme.s(440)
    defaultHeight: Theme.s(300)

    property bool loaded: false
    FileView {
        id: file
        path: Paths.state + "/quickshell/user/notes.txt"
        onLoaded: { if (!editor.activeFocus || !root.loaded) editor.text = text(); root.loaded = true; }
        onLoadFailed: root.loaded = true
    }
    Timer { id: saveLater; interval: 500; onTriggered: file.setText(editor.text) }

    // Viñetas copiables: posición de cada línea "- texto" (salvo la que se está editando)
    property var bullets: []
    function findBullets() {
        const out = [], text = editor.text, re = /(.*?)(\r?\n|$)/g;
        let m;
        while ((m = re.exec(text)) !== null) {
            const b = m[1].match(/^\s*-\s+(.*\S)\s*$/);
            const start = m.index, end = start + m[1].length;
            if (b && !(editor.cursorPosition >= start && editor.cursorPosition <= end && editor.activeFocus))
                out.push({ text: b[1], y: editor.positionToRectangle(start).y });
            if (m[2] === "") break;
        }
        bullets = out;
    }
    Timer { id: bulletsLater; interval: 60; onTriggered: root.findBullets() }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radiusCard
        color: Theme.layer2

        Flickable {
            id: flick
            anchors { fill: parent; margins: Theme.s(4); bottomMargin: Theme.s(22) }
            contentHeight: editor.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            function ensureVisible(r) {
                if (contentY >= r.y) contentY = r.y;
                else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height;
            }

            TextEdit {
                id: editor
                width: flick.width
                padding: Theme.s(14)
                rightPadding: Theme.s(40)
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                selectByMouse: true
                persistentSelection: true
                color: Theme.text
                selectionColor: Theme.primaryContainer
                selectedTextColor: Theme.textOnPrimaryContainer
                font.family: Theme.font
                font.pixelSize: Theme.s(13)
                onTextChanged: { if (activeFocus) saveLater.restart(); bulletsLater.restart(); }
                onCursorRectangleChanged: { flick.ensureVisible(cursorRectangle); bulletsLater.restart(); }
                onWidthChanged: bulletsLater.restart()

                Label {
                    visible: editor.text === ""
                    x: editor.padding; y: editor.padding
                    width: editor.width - editor.padding * 2
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    verticalAlignment: Text.AlignTop
                    text: "Write something here…\nStart a line with \"- \" to get a copy button:\n\n- 4x Slab\n- 1x Sticky Piston"
                    color: Theme.textDim
                }
            }

            Repeater {
                model: root.bullets
                delegate: BarButton {
                    id: copy
                    required property var modelData
                    property bool done: false
                    x: flick.width - width - Theme.s(8)
                    y: modelData.y + (Theme.s(13) * 1.4 - height) / 2
                    implicitWidth: Theme.s(24); implicitHeight: Theme.s(24)
                    tooltip: "Copy"
                    onClicked: { Quickshell.clipboardText = copy.modelData.text; done = true; reset.restart(); }
                    Timer { id: reset; interval: 800; onTriggered: copy.done = false }
                    Icon { text: copy.done ? "check" : "content_copy"; size: Theme.s(15); color: copy.done ? Theme.primary : Theme.textDim }
                }
            }
        }

        Label {
            anchors { right: parent.right; bottom: parent.bottom; margins: Theme.s(6); rightMargin: Theme.s(12) }
            text: saveLater.running ? "Saving…" : "Saved"
            color: Theme.textDim; font.pixelSize: Theme.s(11)
        }
    }
}
