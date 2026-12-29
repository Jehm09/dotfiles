pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// About: summary of the machine (distro, kernel, versions and hardware) and credits. The data is gathered
// by scripts/system/about.py once when the page opens.
Page {
    id: page
    title: "About"
    description: "This computer, the system it runs and where the shell comes from."

    property var info: null
    Process {
        running: true
        command: ["python3", "-B", Quickshell.shellPath("scripts/system/about.py")]
        stdout: StdioCollector { onStreamFinished: { try { page.info = JSON.parse(text); } catch (e) {} } }
    }

    // MemTotal excludes what the firmware reserves: round to a multiple of 2 GB (what the label says)
    function ramText(bytes) { return `${Math.ceil(bytes / 1073741824 / 2) * 2} GB`; }
    // The maker's speed; for a model that isn't listed, what its connection allows
    function speedText(d) {
        const n = mbs => mbs.toLocaleString(Qt.locale("en_US"), "f", 0).replace(/,/g, " ");
        return d.read ? `up to ${n(d.read)} MB/s read, ${n(d.write)} MB/s write` : d.linkMax ? `connection up to ${n(d.linkMax)} MB/s` : "";
    }
    function sizeText(bytes) { return bytes >= 1099511627776 ? `${(bytes / 1099511627776).toFixed(1)} TB` : `${Math.round(bytes / 1073741824)} GB`; }
    // ---------- header ----------
    Rectangle {
        width: parent.width
        height: Theme.s(96)
        radius: Theme.radiusCard
        color: Theme.layer1
        border.width: 1; border.color: Theme.line
        AppIcon {
            id: logo
            x: Theme.s(20); anchors.verticalCenter: parent.verticalCenter
            size: Theme.s(56)
            source: page.info?.logo ? (Quickshell.iconPath(page.info.logo, true) || Quickshell.iconPath("distributor-logo-" + page.info.distroId, true)) : ""
            fallback: "computer"
        }
        Column {
            anchors { left: logo.right; leftMargin: Theme.s(18); verticalCenter: parent.verticalCenter }
            spacing: Theme.s(3)
            Label { text: page.info?.distro ?? "…"; color: Theme.textHi; font.pixelSize: Theme.s(20); font.weight: Font.DemiBold }
            Label { text: page.info ? `${page.info.user}@${page.info.host} · Linux ${page.info.kernel} · ${page.info.arch}` : ""; color: Theme.textDim }
            Label { text: "up " + Uptime.text.replace(/^up\s*/, ""); color: Theme.textDim; font.pixelSize: Theme.s(12) }
        }
    }

    // ---------- system ----------
    Section {
        icon: "terminal"; title: "System"
        SettingRow { divider: false; icon: "deployed_code"; label: "Distribution"; description: page.info ? `${page.info.versions.packages} packages (pacman)` : ""
            Label { text: page.info?.distro ?? ""; color: Theme.textDim } }
        SettingRow { icon: "memory"; label: "Kernel"; Label { text: page.info ? `Linux ${page.info.kernel}` : ""; color: Theme.textDim } }
        SettingRow { icon: "desktop_windows"; label: "Compositor"; description: page.info?.session ? `${page.info.session} session` : ""
            Label { text: page.info?.versions.hyprland ? `Hyprland ${page.info.versions.hyprland}` : ""; color: Theme.textDim } }
        SettingRow { icon: "widgets"; label: "Shell"; description: Quickshell.shellDir
            Label { text: page.info?.versions.quickshell ? `Quickshell ${page.info.versions.quickshell}` : ""; color: Theme.textDim } }
    }

    // ---------- hardware ----------
    Section {
        icon: "developer_board"; title: "Hardware"
        SettingRow { divider: false; icon: "memory"; label: "Processor"
            description: page.info ? `${page.info.cpu.cores} cores · ${page.info.cpu.threads} threads${page.info.cpu.maxGhz ? ` · up to ${page.info.cpu.maxGhz} GHz` : ""}` : ""
            Label { text: page.info?.cpu.model ?? ""; color: Theme.textDim } }
        Repeater {
            model: page.info?.gpus ?? []
            SettingRow {
                id: gpuRow
                required property var modelData
                icon: "developer_board"; label: "Graphics"; description: modelData.driver ?? ""
                Label { text: gpuRow.modelData.name; color: Theme.textDim }
            }
        }
        SettingRow { icon: "memory_alt"; label: "Memory"
            description: page.info ? page.info.memory.swaps.map(w => `${w.name} ${page.sizeText(w.size)}`).join(" · ") : ""
            Label { text: page.info ? page.ramText(page.info.memory.total) : ""; color: Theme.textDim } }
        Repeater {
            model: page.info?.disks ?? []
            SettingRow {
                id: diskRow
                required property var modelData
                icon: "hard_drive"; label: "Storage"; description: [modelData.link || modelData.kind, `/dev/${modelData.dev}`, page.speedText(modelData)].filter(x => x).join(" · ")
                Label { text: `${diskRow.modelData.model} · ${diskRow.modelData.sizeText}`; color: Theme.textDim }
            }
        }
        SettingRow { icon: "developer_board"; label: "Motherboard"; description: page.info?.board.bios ? `BIOS ${page.info.board.bios}` : ""
            Label { text: page.info?.board.name ?? ""; color: Theme.textDim } }
        Repeater {
            model: page.info?.monitors ?? []
            SettingRow {
                id: monRow
                required property var modelData
                icon: "monitor"; label: "Display"; description: `${modelData.name}${modelData.scale !== 1 ? ` · scale ${modelData.scale}` : ""}`
                Label { text: `${monRow.modelData.model} · ${monRow.modelData.mode}`; color: Theme.textDim }
            }
        }
    }

    // ---------- credits ----------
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
}
