import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

Page {
    id: page
    title: "Services"
    description: "Things the shell fetches on its own."
    readonly property var w: Config.options.weather

    Section {
        icon: "partly_cloudy_day"; title: "Weather"; subtitle: Weather.ready ? `${Weather.temperature}°C · ${Weather.description}` : ""
        SettingRow { divider: false; label: "City"; description: "Open-Meteo, no account needed"
            Rectangle {
                width: Theme.s(220); height: Theme.s(30); radius: Theme.radiusControl
                color: Theme.layer2; border.width: 1; border.color: city.activeFocus ? Theme.primary : Theme.line
                TextInput {
                    id: city
                    anchors { fill: parent; leftMargin: Theme.s(8); rightMargin: Theme.s(8) }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.s(12); clip: true
                    text: page.w.city
                    onEditingFinished: page.w.city = text.trim()
                }
            }
        }
        SettingRow { label: "Refresh every"
            ValueSlider { value: page.w.refreshMinutes; from: 5; to: 120; stepSize: 5; suffix: " min"; onMoved: v => page.w.refreshMinutes = v } }
    }
}
