pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Monitores. El principal (primero de display.order) decide dónde van el reloj del escritorio, el
// monitor primario de XWayland y el orden de los workspaces; lo aplican los scripts de pantallas.
Page {
    id: page
    title: "Display"
    description: "Your monitors as Hyprland sees them. The main one gets the desktop clock, the first workspaces and is primary for X11 games."
    readonly property var mons: Hyprland.monitors.values.map(m => m.lastIpcObject).filter(m => m && m.name)
    Component.onCompleted: Hyprland.refreshMonitors()

    function setMain(desc) {
        // display.order en el config.json compartido; watch.sh lo aplica solo
        Quickshell.execDetached(["bash", "-c",
            "f=\"$1\"; jq --arg d \"$2\" '.display.order = ([$d] + ((.display.order // []) - [$d]))' \"$f\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\"",
            "_", Paths.iiConfigJson, desc]);
    }

    Section {
        icon: "desktop_windows"; title: "Main monitor"
        ChoiceList {
            options: page.mons.map(m => ({ value: m.description, label: m.model || m.name, sub: `${m.name} · ${m.width}×${m.height} @ ${Math.round(m.refreshRate)} Hz · scale ${m.scale}`, icon: "monitor" }))
            value: page.mons.find(m => m.name === Screens.mainName)?.description
            onPicked: v => page.setMain(v)
        }
    }
    // display.workspaces y display.vrr del config.json compartido: el vigilante de pantallas
    // (`shellctl display watch`, o watch.sh en la sesión de end-4) los pasa a workspaces.lua / monitors.lua
    readonly property var ws: IiConfig.data?.display?.workspaces ?? ({})
    readonly property int perMonitor: Math.max(1, ws.perMonitor ?? 5)
    Section {
        icon: "workspaces"; title: "Workspaces"
        SettingRow {
            divider: false
            icon: "view_column"
            label: "Workspaces per monitor"
            description: `Each monitor gets its own set, in the main-monitor order: 1–${page.perMonitor} on the first, ${page.perMonitor + 1}–${page.perMonitor * 2} on the second…`
            Row {
                spacing: Theme.s(4)
                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); baseColor: Theme.layer2; enabled: page.perMonitor > 1
                    onClicked: IiConfig.write(".display.workspaces.perMonitor", page.perMonitor - 1)
                    Icon { text: "remove"; color: parent.enabled ? Theme.text : Theme.textDim } }
                Label { width: Theme.s(34); height: Theme.s(30); horizontalAlignment: Text.AlignHCenter; text: page.perMonitor; color: Theme.textHi; font.weight: Font.Medium }
                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); baseColor: Theme.layer2; enabled: page.perMonitor < 30
                    onClicked: IiConfig.write(".display.workspaces.perMonitor", page.perMonitor + 1)
                    Icon { text: "add"; color: parent.enabled ? Theme.text : Theme.textDim } }
            }
        }
        SettingRow {
            icon: "loop"
            label: "Cycle workspaces"
            description: page.ws.cycle ? "Past the last workspace you're back at the first; Ctrl+Super+↑/↓ stay in the same set"
                                       : "Ctrl+Super+↑/↓ open the next set of workspaces on that monitor"
            Switch { checked: !!page.ws.cycle; onToggled: IiConfig.write(".display.workspaces.cycle", !page.ws.cycle) }
        }
    }
    Section {
        icon: "animation"; title: "FreeSync (VRR)"
        SettingRow {
            divider: false
            label: "Variable refresh rate"
            description: "The refresh rate follows the game's frame rate. Only monitors with FreeSync on in their own menu use it."
            Segmented {
                options: [{ value: 0, label: "Off" }, { value: 1, label: "Always" }, { value: 2, label: "Fullscreen" }, { value: 3, label: "Games & video" }]
                value: IiConfig.data?.display?.vrr ?? 0
                onPicked: v => IiConfig.write(".display.vrr", v)
            }
        }
    }
    Section {
        icon: "info"; title: "Details"
        Repeater {
            model: page.mons
            delegate: SettingRow {
                required property var modelData
                required property int index
                divider: index > 0
                label: modelData.description
                description: `Position ${modelData.x}, ${modelData.y} · ${modelData.vrr ? "VRR on" : "VRR off"} · ${modelData.currentFormat ?? ""}`
                Label { text: modelData.focused ? "Focused" : ""; color: Theme.primary }
            }
        }
    }
    Section {
        icon: "construction"; title: "Arrangement, resolution and HDR"
        SettingRow {
            divider: false
            label: "Still in the old Settings"
            description: "The display editor (drag monitors, resolution, refresh, HDR) hasn't moved yet."
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Open" } onClicked: Legacy.open("DisplayConfig") }
        }
    }
}
