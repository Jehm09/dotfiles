pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Weather panel: now, the next hours and the details of today. The week is in the calendar window.
Column {
    id: root
    spacing: Theme.s(14)
    readonly property var hours: Weather.hourly.filter((_, i) => i % 3 === 0).slice(0, 8)

    Item {
        width: parent.width; height: now.implicitHeight
        WeatherIcon { id: icon; anchors.verticalCenter: parent.verticalCenter; name: Weather.icon; size: Theme.s(52); color: Theme.tertiary }
        Column {
            id: now
            anchors { left: icon.right; leftMargin: Theme.s(14); right: more.left; rightMargin: Theme.s(8) }
            Label { text: Weather.temperature + "°C"; color: Theme.textHi; font.pixelSize: Theme.s(28); font.weight: Font.Medium }
            Label { width: parent.width; text: `${Weather.description} · Feels like ${Weather.feelsLike}°` }
            Label { width: parent.width; text: Weather.place || Weather.city; color: Theme.textDim; font.pixelSize: Theme.s(12) }
        }
        BarButton {
            id: more
            anchors { right: parent.right; top: parent.top }
            implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
            tooltip: "Next 7 days"
            Icon { text: "open_in_new"; size: Theme.s(16); color: Theme.textDim }
            onClicked: { GlobalState.panel = ""; GlobalState.openCalendar("", "weather"); }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.line }
    Row {
        width: parent.width
        Repeater {
            model: root.hours
            delegate: Column {
                id: hour
                required property var modelData
                required property int index
                width: root.width / Math.max(1, root.hours.length)
                spacing: Theme.s(4)
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.index === 0 ? "Now" : Qt.formatTime(hour.modelData.time, "HH:mm"); color: Theme.textDim; font.pixelSize: Theme.s(11) }
                WeatherIcon { anchors.horizontalCenter: parent.horizontalCenter; name: hour.modelData.icon; size: Theme.s(22); color: Theme.tertiary }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp + "°"; color: Theme.textHi }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.rain + "%"; color: hour.modelData.rain >= 30 ? Theme.primary : Theme.textDim; font.pixelSize: Theme.s(11) }
            }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Theme.line }
    Row {
        width: parent.width
        Repeater {
            model: [["umbrella", Weather.rainChance + "%", "Rain today"], ["humidity_percentage", Weather.humidity + "%", "Humidity"],
                ["air", Weather.wind + " km/h", "Wind"], ["wb_twilight", Weather.sunset, "Sunset"]]
            delegate: Column {
                id: stat
                required property var modelData
                width: root.width / 4
                spacing: Theme.s(3)
                Icon { anchors.horizontalCenter: parent.horizontalCenter; text: stat.modelData[0]; size: Theme.s(18); color: Theme.primary }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: stat.modelData[1]; color: Theme.textHi }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: stat.modelData[2]; color: Theme.textDim; font.pixelSize: Theme.s(11) }
            }
        }
    }
}
