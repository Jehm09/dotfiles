import QtQuick
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// MangoHud global FPS limit (fps_limit in MangoHud.conf). Open games reload it by themselves.
Column {
    id: root
    property bool inPiece: false
    property string current: "0"
    property bool invalid: false
    readonly property var limitLine: /^[ \t]*fps_limit[ \t]*=[ \t]*(.*)$/m
    // A bit under the monitor's refresh rate: keeps variable refresh working
    readonly property int refresh: Math.round(Screens.ordered.find(m => m.name === OverlayState.screenName)?.refreshRate ?? 144)
    spacing: Theme.s(8)

    FileView {
        id: mango
        path: Paths.home + "/.config/MangoHud/MangoHud.conf"
        watchChanges: true
        // Same inode: doesn't replace the symlink to the repo or break the open games' watch
        atomicWrites: false
        // text() waits for the read: without it, with the file not loaded yet, it would be rewritten empty
        blockLoading: true
        onFileChanged: reload()
        onLoaded: root.current = (text().match(root.limitLine)?.[1] ?? "0").split(",")[0].trim() || "0"
        onLoadFailed: root.current = "0"
    }
    Timer { id: clearError; interval: 1500; onTriggered: root.invalid = false }

    function apply(value) {
        if (!/^\d+$/.test(value)) { invalid = true; clearError.restart(); field.text = ""; return; }
        const content = mango.text(), line = `fps_limit=${parseInt(value)}`;
        mango.setText(limitLine.test(content) ? content.replace(limitLine, line) : content.replace(/\n*$/, "\n") + line + "\n");
        current = String(parseInt(value));
        field.text = "";
    }

    PanelHeader { panel: "fpsLimiter"; title: "FPS limit"; inPiece: root.inPiece }
    Row {
        width: parent.width
        spacing: Theme.s(8)
        Segmented {
            id: presets
            width: parent.width - field.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            fill: true
            options: [{ value: "60", label: "60" }, { value: String(root.refresh - 4), label: String(root.refresh - 4) }, { value: "0", label: "Off" }]
            value: root.current
            onPicked: v => root.apply(v)
        }
        TextBox {
            id: field
            width: Theme.s(112)
            anchors.verticalCenter: parent.verticalCenter
            placeholder: root.invalid ? "Number only" : root.current === "0" ? "Unlimited" : `${root.current} FPS`
            error: root.invalid
            input.inputMethodHints: Qt.ImhDigitsOnly
            onAccepted: root.apply(text.trim())
        }
    }
    Label { width: parent.width; text: "Applies to games running with MangoHud"; color: Theme.textDim; font.pixelSize: Theme.s(12) }
}
