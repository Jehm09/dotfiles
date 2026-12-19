import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

Page {
    id: page
    title: "About"
    property string versions: ""
    Process {
        running: true
        command: ["bash", "-c", "echo \"$(qs --version 2>/dev/null | head -1)\"; echo \"$(Hyprland --version 2>/dev/null | head -1)\"; uname -sr"]
        stdout: StdioCollector { onStreamFinished: page.versions = text.trim() }
    }

    Section {
        icon: "info"; title: "This shell"
        SettingRow { divider: false; label: "Location"; description: Quickshell.shellDir
            Label { text: "up " + Uptime.text.replace(/^up\s*/, ""); color: Theme.textDim } }
        Repeater {
            model: page.versions.split("\n").filter(Boolean)
            delegate: SettingRow { required property string modelData; label: modelData }
        }
    }
    Section {
        icon: "favorite"; title: "Credits"
        SettingRow {
            divider: false
            label: "Based on illogical-impulse by end-4"
            description: "github.com/end-4/dots-hyprland (GPL-3.0). Many services, scripts and ideas come from there."
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Open" } onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/end-4/dots-hyprland"]) }
        }
        SettingRow { label: "Quickshell"; description: "quickshell.org — the toolkit everything here is built with" }
    }
    Section {
        icon: "history"; title: "Old settings"
        SettingRow { divider: false; label: "Pages not moved yet"; description: "Display editor, General, Advanced… open in end-4's Settings window"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Show" } onClicked: GlobalState.openSettings("legacy") } }
    }
}
