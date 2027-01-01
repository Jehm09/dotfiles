pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Weather panel: the sky as it is now with the next hours, and the days ahead. It fills its card (no padding) up to the border.
Item {
    id: root
    property real radius: Theme.radiusCard
    readonly property int pad: Theme.s(16)
    readonly property var hours: Weather.hourly.filter((_, i) => i % 3 === 0).slice(0, 7)
    readonly property color soft: Qt.rgba(1, 1, 1, 0.78)       // white on the sky, in light and dark themes
    implicitHeight: days.y + days.height + Theme.s(12)

    Rectangle {
        id: sky
        x: 1; y: 1
        width: parent.width - 2; height: hoursRow.y + hoursRow.height + Theme.s(14)
        topLeftRadius: root.radius - 1; topRightRadius: topLeftRadius
        gradient: Gradient {
            GradientStop { position: 0; color: Weather.sky[0] }
            GradientStop { position: 1; color: Weather.sky[1] }
        }

        Column {
            id: now
            x: root.pad; y: Theme.s(14)
            width: parent.width - root.pad * 2 - bigIcon.width - Theme.s(12)
            Label { width: parent.width; text: Weather.place.split(",")[0] || Weather.city; color: root.soft }
            Label { text: Weather.temperature + "°"; color: "white"; font.pixelSize: Theme.s(56); font.weight: Font.Light; lineHeight: 0.95 }
            Label { width: parent.width; text: `${Weather.description} · feels like ${Weather.feelsLike}°`; color: "white" }
        }
        WeatherIcon { id: bigIcon; anchors { right: parent.right; rightMargin: root.pad + Theme.s(4); verticalCenter: now.verticalCenter; verticalCenterOffset: Theme.s(8) }
            name: Weather.icon; size: Theme.s(76); color: "white" }
        BarButton {
            anchors { right: parent.right; top: parent.top; margins: Theme.s(8) }
            implicitWidth: Theme.s(30); implicitHeight: Theme.s(30)
            tooltip: "Open in the calendar"
            Icon { text: "open_in_new"; size: Theme.s(16); color: root.soft }
            onClicked: { GlobalState.panel = ""; GlobalState.openCalendar("", "weather"); }
        }
        Row {
            id: hoursRow
            anchors { left: parent.left; right: parent.right; leftMargin: Theme.s(6); rightMargin: Theme.s(6) }
            y: now.y + now.height + Theme.s(16)
            Repeater {
                model: root.hours
                delegate: Column {
                    id: hour
                    required property var modelData
                    required property int index
                    width: hoursRow.width / Math.max(1, root.hours.length)
                    spacing: Theme.s(5)
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.index === 0 ? "Now" : Qt.formatTime(hour.modelData.time, "HH:mm"); color: root.soft; font.pixelSize: Theme.s(12) }
                    WeatherIcon { anchors.horizontalCenter: parent.horizontalCenter; name: hour.modelData.icon; size: Theme.s(21); color: "white" }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp + "°"; color: "white"; font.weight: Font.DemiBold }
                }
            }
        }
    }

    Column {
        id: days
        x: root.pad; y: sky.y + sky.height + Theme.s(8)
        width: parent.width - root.pad * 2
        Repeater {
            model: Weather.daily.slice(0, 5)
            delegate: DayForecast { width: days.width }
        }
        Item {
            width: parent.width; height: Theme.s(30)
            Row {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                Repeater {
                    model: [["humidity_percentage", `${Weather.humidity}%`], ["air", `${Weather.wind} km/h`], ["wb_twilight", Weather.sunset]]
                    delegate: Item {
                        id: stat
                        required property var modelData
                        width: days.width / 3; height: Theme.s(20)
                        Row {
                            anchors.centerIn: parent
                            spacing: Theme.s(6)
                            Icon { anchors.verticalCenter: parent.verticalCenter; text: stat.modelData[0]; size: Theme.s(16); color: Theme.textDim }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: stat.modelData[1]; color: Theme.text; font.pixelSize: Theme.s(12) }
                        }
                    }
                }
            }
        }
    }
}
