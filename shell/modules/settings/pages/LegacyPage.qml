pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Lo que todavía no se pasó: se abre en la ventana de Settings del shell de end-4.
Page {
    title: "Old settings"
    description: "Pages that haven't moved to this shell yet. They open in the old Settings window."

    Section {
        icon: "history"; title: "Not moved yet"
        Repeater {
            model: [
                ["DisplayConfig", "Display editor", "Arrangement, resolution, refresh rate, HDR"],
                ["CalendarConfig", "Calendar", "Holidays and calendar events"],
                ["PerformanceConfig", "Performance", "Kernel, CPU governor, services"],
                ["UpdateConfig", "Update", "System and dotfiles updates"],
                ["GeneralConfig", "General", "Language, keyboard layout"],
                ["AdvancedConfig", "Advanced", "Everything else"]
            ]
            delegate: SettingRow {
                required property var modelData
                required property int index
                divider: index > 0
                label: modelData[1]
                description: modelData[2]
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                    Label { text: "Open" } onClicked: Legacy.open(modelData[0]) }
            }
        }
    }
}
