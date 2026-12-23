import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Reloj "Words": la hora en palabras ("it's two to ten in the evening"), lo importante resaltado.
Column {
    id: root
    required property var cfg
    required property date now
    property real k: 1
    spacing: Theme.s(14 * k)

    readonly property var numbers: ["twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "eleven", "twelve", "thirteen", "fourteen", "quarter", "sixteen", "seventeen", "eighteen", "nineteen", "twenty"]
    function minuteWord(m) {
        if (m === 30) return "half";
        if (m <= 20) return numbers[m];
        return "twenty-" + numbers[m - 20];
    }
    function period(h) {
        if (h >= 5 && h < 12) return "in the morning";
        if (h >= 12 && h < 17) return "in the afternoon";
        if (h >= 17 && h < 23) return "in the evening";
        return "at night";
    }
    readonly property string phrase: {
        const h = now.getHours(), m = now.getMinutes();
        const to = m > 30, hour = (h + (to ? 1 : 0)) % 24;
        const hw = `<b>${numbers[hour % 12]}</b>`;
        let core;
        if (m === 0) core = `${hw} o'clock`;
        else core = `<b>${minuteWord(to ? 60 - m : m)}</b> ${to ? "to" : "past"} ${hw}`;
        return `it's ${core} ${period(hour)}`;
    }

    Text {
        width: Theme.s(520 * root.k)
        wrapMode: Text.WordWrap
        textFormat: Text.StyledText
        lineHeight: 1.05
        text: root.phrase.replace(/<b>/g, `<font color="${Theme.textHi}"><b>`).replace(/<\/b>/g, "</b></font>")
        color: Qt.rgba(Theme.textHi.r, Theme.textHi.g, Theme.textHi.b, 0.35)
        font.family: Theme.font
        font.pixelSize: Theme.s(46 * root.k)
        font.weight: Font.DemiBold
    }
    Row {
        visible: root.cfg.showDate || (root.cfg.showWeather && Weather.ready)
        spacing: Theme.s(6 * root.k)
        Label {
            visible: root.cfg.showDate
            text: Qt.locale().toString(root.now, "dddd, d MMMM") + (root.cfg.showWeather && Weather.ready ? "  ·" : "")
            color: Theme.text; font.pixelSize: Theme.s(18 * root.k); anchors.verticalCenter: parent.verticalCenter
        }
        Icon { visible: root.cfg.showWeather && Weather.ready; text: Weather.icon; fill: true; size: Theme.s(19 * root.k); color: Theme.tertiary
            anchors.verticalCenter: parent.verticalCenter }
        Label { visible: root.cfg.showWeather && Weather.ready; text: Weather.temperature + "°"
            color: Theme.text; font.pixelSize: Theme.s(18 * root.k); anchors.verticalCenter: parent.verticalCenter }
    }
}
