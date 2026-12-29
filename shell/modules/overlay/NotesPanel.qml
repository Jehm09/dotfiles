pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets

// Quick notes (notes.txt). "- something" lines get a button to copy that text.
Column {
    id: root
    property bool inPiece: false
    spacing: Theme.s(8)

    property bool loaded: false
    FileView {
        id: file
        printErrors: false      // no notes yet
        watchChanges: true      // the pinned copy and the one in the bar are the same notes
        onFileChanged: reload()
        path: Paths.state + "/quickshell/user/notes.txt"
        onLoaded: { if (!editor.activeFocus || !root.loaded) editor.text = text(); root.loaded = true; }
        onLoadFailed: root.loaded = true
    }
    Timer { id: saveLater; interval: 500; onTriggered: file.setText(editor.text) }

    // Copyable bullets: position of each "- text" line (except the one being edited)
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

    PanelHeader { panel: "notes"; title: "Notes"; inPiece: root.inPiece }
    Rectangle {
        width: parent.width; height: Theme.s(200)
        radius: Theme.radiusControl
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
                padding: Theme.s(10)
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
                    text: "Write something here…\nStart a line with \"- \" to get a copy button"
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
