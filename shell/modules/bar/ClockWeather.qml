import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Date · time · weather, in the middle of the bar. Each opens its own panel; a right click, the calendar window.
// Changes animate like the desktop clocks: the date blurs, the time digits roll, the
// degrees count and the weather icon fades (only while changing: idle they cost nothing)
Row {
    id: root
    spacing: Theme.s(2)

    SystemClock { id: clock; precision: SystemClock.Minutes }

    BarButton {
        id: dateButton
        active: GlobalState.panel === "calendar"
        anchors.verticalCenter: parent.verticalCenter
        padding: Theme.s(10)
        spacing: Theme.s(8)
        opensPanel: true
        onClicked: m => m.button === Qt.RightButton ? GlobalState.openCalendar("", "day") : GlobalState.togglePanel("calendar", dateButton)
        SwapText { text: Qt.formatDateTime(clock.date, "ddd, MMM d"); color: Theme.textDim; renderType: Text.NativeRendering; anchors.verticalCenter: parent.verticalCenter }
        RollingTime { text: Qt.formatTime(clock.date, "HH:mm"); color: Theme.textHi; weight: Font.Medium; renderType: Text.NativeRendering; anchors.verticalCenter: parent.verticalCenter }
    }
    VSep { visible: Weather.ready; anchors.verticalCenter: parent.verticalCenter }
    BarButton {
        id: weatherButton
        active: GlobalState.panel === "weather"
        visible: Weather.ready
        anchors.verticalCenter: parent.verticalCenter
        padding: Theme.s(10)
        spacing: Theme.s(4)
        opensPanel: true
        onClicked: m => m.button === Qt.RightButton ? GlobalState.openCalendar("", "weather") : GlobalState.togglePanel("weather", weatherButton)
        WeatherSwap { name: Weather.icon; size: Theme.s(16); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
        CountText { value: Weather.temperature; format: "%1°C"; anchors.verticalCenter: parent.verticalCenter }
    }
}
