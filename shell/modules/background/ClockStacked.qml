import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Reloj "Stacked": horas arriba y minutos abajo, gruesos; el minuto en el color de acento.
Column {
    id: root
    required property var cfg
    required property date now
    property real k: 1
    spacing: Theme.s(10 * k)

    Column {
        spacing: -Theme.s(34 * k)
        Repeater {
            model: [{ text: Qt.formatTime(root.now, "HH"), color: Theme.textHi }, { text: Qt.formatTime(root.now, "mm"), color: Theme.primary }]
            Label {
                required property var modelData
                text: modelData.text
                color: modelData.color
                font.pixelSize: Theme.s(150 * root.k)
                font.weight: Font.ExtraBold
                font.letterSpacing: -Theme.s(5 * root.k)
                renderType: Text.QtRendering
            }
        }
    }
    Row {
        visible: root.cfg.showDate || (root.cfg.showWeather && Weather.ready)
        spacing: Theme.s(6 * root.k)
        leftPadding: Theme.s(4 * root.k)
        Label {
            visible: root.cfg.showDate
            text: Qt.locale().toString(root.now, "ddd d MMM") + (root.cfg.showWeather && Weather.ready ? "  ·" : "")
            color: Theme.textHi; font.pixelSize: Theme.s(19 * root.k); font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
        Icon { visible: root.cfg.showWeather && Weather.ready; text: Weather.icon; fill: true; size: Theme.s(20 * root.k); color: Theme.tertiary
            anchors.verticalCenter: parent.verticalCenter }
        Label { visible: root.cfg.showWeather && Weather.ready; text: Weather.temperature + "°"
            color: Theme.textHi; font.pixelSize: Theme.s(19 * root.k); font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
    }
}
