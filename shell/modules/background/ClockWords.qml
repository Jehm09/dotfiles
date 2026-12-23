import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Reloj "Words": la hora en palabras ("it's two to ten in the evening"), lo importante resaltado. Cada palabra es
// una pieza: solo la que cambia se transforma y la línea se reacomoda suave (mockup 36).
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
    // [{ t, b }]: b = resaltada
    readonly property var words: {
        const h = now.getHours(), m = now.getMinutes();
        const to = m > 30, hour = (h + (to ? 1 : 0)) % 24;
        const hw = { t: numbers[hour % 12], b: true };
        const core = m === 0 ? [hw, { t: "o'clock" }] : [{ t: minuteWord(to ? 60 - m : m), b: true }, { t: to ? "to" : "past" }, hw];
        return [{ t: "it's" }, ...core, ...period(hour).split(" ").map(t => ({ t: t }))];
    }
    readonly property real wordSize: Theme.s(46 * k)

    // Por posición: la palabra de cada lugar cambia; las que sobran se van achicando hasta desaparecer
    Flow {
        width: Theme.s(520 * root.k)
        spacing: root.wordSize * 0.26
        Repeater {
            model: 8
            SwapText {
                required property int index
                readonly property var word: root.words[index] ?? null
                visible: text !== "" || running
                text: word?.t ?? ""
                delay: index * 40
                color: word?.b ? Theme.textHi : Qt.rgba(Theme.textHi.r, Theme.textHi.g, Theme.textHi.b, 0.35)
                Behavior on color { ColorAnim { duration: Math.round(500 * Theme.motion) } }
                pixelSize: root.wordSize
                weight: word?.b ? Font.Bold : Font.DemiBold
            }
        }
    }
    Row {
        visible: root.cfg.showDate || (root.cfg.showWeather && Weather.ready)
        spacing: Theme.s(6 * root.k)
        SwapText {
            visible: root.cfg.showDate
            text: Qt.locale().toString(root.now, "dddd, d MMMM") + (root.cfg.showWeather && Weather.ready ? "  ·" : "")
            color: Theme.text; pixelSize: Theme.s(18 * root.k); anchors.verticalCenter: parent.verticalCenter
        }
        WeatherSwap { visible: root.cfg.showWeather && Weather.ready; name: Weather.icon; size: Theme.s(19 * root.k); color: Theme.tertiary
            anchors.verticalCenter: parent.verticalCenter }
        CountText { visible: root.cfg.showWeather && Weather.ready; value: Weather.temperature; format: "%1°"
            color: Theme.text; font.pixelSize: Theme.s(18 * root.k); anchors.verticalCenter: parent.verticalCenter }
    }
}
