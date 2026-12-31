import QtQuick
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets
import qs.modules.sidebar

Page {
    id: page
    title: "Quick"
    description: "The buttons of the controls (Super+N): the first three go with their state, the next five below, and the rest in All."
    readonly property var sb: Config.options.sidebar
    // The ones not in the controls: added from here (at the end)
    readonly property var available: Toggles.catalog.filter(t => !Array.from(sb.tiles).includes(t.id))

    Section {
        icon: "view_module"; title: "Controls buttons"
        subtitle: "Drag to reorder · × removes it"

        // The same buttons, editable right here
        Item { width: parent.width; height: Theme.s(16) }
        Item {
            width: parent.width; height: editor.height + Theme.s(16)
            QuickTiles { id: editor; editMode: true; width: Math.min(parent.width, Theme.s(416)); anchors.horizontalCenter: parent.horizontalCenter }
        }
        SettingRow {
            divider: true
            label: "Add to the controls"
            description: page.available.length ? "Click one to add it at the end" : "Every button is already in the controls"
        }
        Flow {
            width: parent.width
            visible: page.available.length > 0
            bottomPadding: Theme.s(14)
            spacing: Theme.s(8)
            Repeater {
                model: page.available
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    width: chipRow.implicitWidth + Theme.s(24); height: Theme.s(34)
                    radius: Theme.radiusControl
                    color: chipArea.containsMouse ? Theme.layer3 : Theme.layer2
                    border.width: 1; border.color: Theme.line
                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: Theme.s(8)
                        Icon { text: "add"; size: Theme.s(16); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                        Icon { text: chip.modelData.icon; size: Theme.s(17); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: chip.modelData.name; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: page.sb.tiles = [...Array.from(page.sb.tiles), chip.modelData.id] }
                }
            }
        }
        SettingRow { label: "Night light temperature"; description: "Lower is warmer"
            ValueSlider { value: page.sb.nightLightTemp; from: 2500; to: 6000; stepSize: 100; suffix: " K"; onMoved: v => page.sb.nightLightTemp = v } }
    }

    Section {
        icon: "wifi"; title: "Connectivity"
        SettingRow { label: "Wi-Fi"; divider: false
            Switch { checked: Networking.wifiEnabled; onToggled: Networking.wifiEnabled = !Networking.wifiEnabled } }
        SettingRow { label: "Bluetooth"
            Switch { checked: Bluetooth.defaultAdapter?.enabled ?? false; onToggled: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled } }
    }
    Section {
        icon: "do_not_disturb_on"; title: "Focus"
        SettingRow { label: "Do not disturb"; description: "Only critical notifications pop up"; divider: false
            Switch { checked: GlobalState.doNotDisturb; onToggled: GlobalState.doNotDisturb = !GlobalState.doNotDisturb } }
        SettingRow { label: "Keep awake"; description: "The screen won't lock or turn off"
            Switch { checked: Idle.inhibit; onToggled: Idle.toggle() } }
        SettingRow { label: "Game mode"; description: "Turns off Hyprland animations, blur and shadows"
            Switch { checked: Toggles.gameMode; onToggled: Toggles.toggleGameMode() } }
    }
    Section {
        icon: "bolt"; title: "Power"
        SettingRow { label: "Power profile"; divider: false
            Segmented {
                options: [
                    { value: PowerProfile.PowerSaver, label: "Saver", icon: "energy_savings_leaf" },
                    { value: PowerProfile.Balanced, label: "Balanced", icon: "balance" },
                    { value: PowerProfile.Performance, label: "Performance", icon: "bolt" }
                ]
                value: PowerProfiles.profile
                onPicked: v => PowerProfiles.profile = v
            }
        }
        SettingRow { label: "Session"; description: "Lock, sleep, restart or shut down"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Open session menu" } onClicked: { GlobalState.settingsOpen = false; GlobalState.show("session"); } }
        }
    }
    Section {
        icon: "dark_mode"; title: "Theme"
        SettingRow { label: "Dark mode"; divider: false
            Switch { checked: Toggles.darkMode; onToggled: Toggles.toggleDarkMode() } }
    }
}
