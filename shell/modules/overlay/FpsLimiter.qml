import QtQuick
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services

// MangoHud global FPS limit (fps_limit in MangoHud.conf). Open games reload it by themselves.
OverlayWidget {
    id: root
    widgetId: "fpsLimiter"
    minWidth: Theme.s(290)
    minHeight: Theme.s(96)

    property string current: ""
    property string status: ""          // "" | ok | error
    readonly property var limitLine: /^[ \t]*fps_limit[ \t]*=[ \t]*(.*)$/m

    FileView {
        id: mango
        path: Paths.home + "/.config/MangoHud/MangoHud.conf"
        watchChanges: true
        // Same inode: doesn't replace the symlink to the repo or break the open games' watch
        atomicWrites: false
        // text() waits for the read: without it, with the file not loaded yet, it would be rewritten empty
        blockLoading: true
        onFileChanged: reload()
        onLoaded: { const m = text().match(root.limitLine); root.current = m ? m[1].trim() : ""; }
        onLoadFailed: root.current = ""
    }
    Timer { id: resetStatus; interval: 1200; onTriggered: root.status = "" }

    function label(limit) {
        if (limit === "" || limit === "0") return "Unlimited";
        return limit.split(",").map(v => v.trim()).join(" / ") + " FPS";
    }
    function apply() {
        const value = field.text.trim();
        if (!/^\d+$/.test(value)) { status = "error"; resetStatus.restart(); field.text = ""; return; }
        const content = mango.text();
        const line = `fps_limit=${parseInt(value)}`;
        mango.setText(limitLine.test(content) ? content.replace(limitLine, line) : content.replace(/\n*$/, "\n") + line + "\n");
        current = String(parseInt(value));
        status = "ok"; resetStatus.restart(); field.text = "";
    }

    Column {
        anchors { fill: parent; margins: Theme.s(10) }
        spacing: Theme.s(10)
        Label { text: "Global limit: " + root.label(root.current); color: Theme.textDim }
        Row {
            width: parent.width
            spacing: Theme.s(6)
            TextBox {
                id: field
                width: parent.width - apply.width - parent.spacing
                placeholder: root.status === "error" ? "Enter a whole number" : "New limit (0 = unlimited)"
                error: root.status === "error"
                input.inputMethodHints: Qt.ImhDigitsOnly
                onAccepted: root.apply()
            }
            BarButton {
                id: apply
                implicitWidth: Theme.s(36); implicitHeight: Theme.s(32)
                baseColor: field.text.length > 0 ? Theme.primary : Theme.layer2
                tooltip: "Save"
                onClicked: root.apply()
                Icon { text: root.status === "ok" ? "check" : root.status === "error" ? "close" : "save"
                    color: field.text.length > 0 ? Theme.textOnPrimary : Theme.textDim }
            }
        }
    }
}
