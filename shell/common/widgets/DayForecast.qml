import QtQuick
import qs.common
import qs.services

// A day of the week ahead: icon, rain and its range of temperatures within the week's, colored by real temperature.
Item {
    id: day
    required property var modelData
    required property int index
    readonly property int weekMin: Math.min(...Weather.daily.map(d => d.min))
    readonly property int weekMax: Math.max(...Weather.daily.map(d => d.max))
    property color ring: Theme.bg            // what is behind, around the dot
    height: Theme.s(34)
    Label { id: dayName; width: Theme.s(62); anchors.verticalCenter: parent.verticalCenter
        text: day.index === 0 ? "Today" : Qt.formatDateTime(day.modelData.date, "ddd d"); color: day.index === 0 ? Theme.textHi : Theme.text }
    WeatherIcon { id: dayIcon; anchors { left: dayName.right; verticalCenter: parent.verticalCenter }
        name: day.modelData.icon; size: Theme.s(20); color: Theme.tertiary }
    Label { id: dayRain; width: Theme.s(44); anchors { left: dayIcon.right; leftMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
        text: day.modelData.rain >= 30 ? day.modelData.rain + "%" : ""; color: Theme.primary; font.pixelSize: Theme.s(11.5) }
    Label { id: dayMin; width: Theme.s(34); horizontalAlignment: Text.AlignRight; anchors { left: dayRain.right; verticalCenter: parent.verticalCenter }
        text: day.modelData.min + "°"; color: Theme.textDim }
    Label { id: dayMax; width: Theme.s(34); horizontalAlignment: Text.AlignRight; anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        text: day.modelData.max + "°"; color: Theme.textHi }
    // The day's range within the week's range
    Rectangle {
        id: track
        anchors { left: dayMin.right; right: dayMax.left; margins: Theme.s(10); verticalCenter: parent.verticalCenter }
        height: Theme.s(4); radius: height / 2
        color: Theme.layer3
        readonly property real span: Math.max(1, day.weekMax - day.weekMin)
        function xOf(t) { return Math.max(0, Math.min(width, width * (t - day.weekMin) / span)); }
        // Colored by real temperature (Weather.tempColor): each segment in the color of its degrees
        Rectangle {
            id: dayFill
            readonly property real lo: day.modelData.min
            readonly property real hi: day.modelData.max
            function at(p) { return Weather.tempColor(lo + (hi - lo) * p); }
            x: track.xOf(lo)
            width: Math.max(track.height, track.xOf(hi) - x)
            height: parent.height; radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: dayFill.at(0) }
                GradientStop { position: 0.25; color: dayFill.at(0.25) }
                GradientStop { position: 0.5; color: dayFill.at(0.5) }
                GradientStop { position: 0.75; color: dayFill.at(0.75) }
                GradientStop { position: 1; color: dayFill.at(1) }
            }
        }
        // Now: the current temperature on today's bar
        Rectangle {
            visible: day.index === 0
            width: Theme.s(15); height: width; radius: width / 2   // 10 px white + background ring
            x: Math.round(track.xOf(Weather.temperature) - width / 2)
            anchors.verticalCenter: parent.verticalCenter
            color: "white"
            border.width: Theme.s(2.5); border.color: day.ring
        }
    }
}
