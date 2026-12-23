import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Fecha · hora · clima, al centro de la barra. Fecha/hora abre el calendario; el clima, su sección del clima.
// Al cambiar se animan como los relojes del escritorio: la fecha se desenfoca, los dígitos de la hora ruedan, los
// grados cuentan y el ícono del clima se funde (solo mientras cambian: quietos no gastan nada)
Row {
    id: root
    spacing: Theme.s(2)

    SystemClock { id: clock; precision: SystemClock.Minutes }

    BarButton {
        anchors.verticalCenter: parent.verticalCenter
        padding: Theme.s(10)
        spacing: Theme.s(8)
        onClicked: GlobalState.openCalendar("", "day")
        SwapText { text: Qt.formatDate(clock.date, "ddd, MMM d"); color: Theme.textDim; renderType: Text.NativeRendering; anchors.verticalCenter: parent.verticalCenter }
        RollingTime { text: Qt.formatTime(clock.date, "HH:mm"); color: Theme.textHi; weight: Font.Medium; renderType: Text.NativeRendering; anchors.verticalCenter: parent.verticalCenter }
    }
    VSep { visible: Weather.ready; anchors.verticalCenter: parent.verticalCenter }
    BarButton {
        visible: Weather.ready
        anchors.verticalCenter: parent.verticalCenter
        padding: Theme.s(10)
        spacing: Theme.s(4)
        onClicked: GlobalState.openCalendar("", "weather")
        WeatherSwap { name: Weather.icon; size: Theme.s(16); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
        CountText { value: Weather.temperature; format: "%1°C"; anchors.verticalCenter: parent.verticalCenter }
    }
}
