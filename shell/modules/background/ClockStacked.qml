import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Reloj "Stacked": horas arriba y minutos abajo, gruesos; el minuto en el color de acento. Los cambios se animan
// como en el mockup 36 (dígitos que ruedan, fecha que se desenfoca, grados que cuentan).
Column {
    id: root
    required property var cfg
    required property date now
    property real k: 1
    spacing: Theme.s(10 * k)

    Column {
        spacing: -Theme.s(34 * k)
        Repeater {
            model: [{ format: "HH", color: Theme.textHi }, { format: "mm", color: Theme.primary }]
            RollingTime {
                required property var modelData
                text: Qt.formatTime(root.now, modelData.format)
                color: modelData.color
                pixelSize: Theme.s(150 * root.k)
                weight: Font.ExtraBold
                letterSpacing: -Theme.s(5 * root.k)
            }
        }
    }
    Row {
        visible: root.cfg.showDate || (root.cfg.showWeather && Weather.ready)
        spacing: Theme.s(6 * root.k)
        leftPadding: Theme.s(4 * root.k)
        SwapText {
            visible: root.cfg.showDate
            text: Qt.locale().toString(root.now, "ddd d MMM") + (root.cfg.showWeather && Weather.ready ? "  ·" : "")
            color: Theme.textHi; pixelSize: Theme.s(19 * root.k); weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
        WeatherSwap { visible: root.cfg.showWeather && Weather.ready; name: Weather.icon; size: Theme.s(20 * root.k); color: Theme.tertiary
            anchors.verticalCenter: parent.verticalCenter }
        CountText { visible: root.cfg.showWeather && Weather.ready; value: Weather.temperature; format: "%1°"
            color: Theme.textHi; font.pixelSize: Theme.s(19 * root.k); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
    }
}
