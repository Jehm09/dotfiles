import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Fecha · hora · clima, al centro de la barra. Fecha/hora abre el calendario; el clima, su sección del clima.
Row {
    id: root
    spacing: Theme.s(2)

    SystemClock { id: clock; precision: SystemClock.Minutes }

    BarButton {
        anchors.verticalCenter: parent.verticalCenter
        padding: Theme.s(10)
        spacing: Theme.s(8)
        onClicked: GlobalState.openCalendar("", "day")
        Label { text: Qt.formatDate(clock.date, "ddd, MMM d"); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
        Label { text: Qt.formatTime(clock.date, "HH:mm"); color: Theme.textHi; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
    }
    VSep { visible: Weather.ready; anchors.verticalCenter: parent.verticalCenter }
    BarButton {
        visible: Weather.ready
        anchors.verticalCenter: parent.verticalCenter
        padding: Theme.s(10)
        spacing: Theme.s(4)
        onClicked: GlobalState.openCalendar("", "weather")
        Icon { text: Weather.icon; fill: true; size: Theme.s(16); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
        Label { text: Weather.temperature + "°C"; anchors.verticalCenter: parent.verticalCenter }
    }
}
