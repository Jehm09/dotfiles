import QtQuick
import QtQuick.Effects
import qs.common
import qs.common.widgets
import qs.services

// Reloj "Glass": tarjeta de vidrio esmerilado con hora, fecha, cuánto va del día, clima y el próximo evento.
// backdrop: lo que hay detrás (el fondo del escritorio) para desenfocarlo; sin él, solo el vidrio translúcido.
Item {
    id: root
    required property var cfg
    required property date now
    property real k: 1
    property Item backdrop: null
    // Cambia cuando el reloj se mueve: vuelve a calcular qué parte del fondo queda detrás
    property var moveKey

    readonly property real pad: Theme.s(22 * k)
    width: Theme.s(380 * k)
    height: content.height + pad * 2

    readonly property var nextEvent: cfg.showEvent ? (CalendarEvents.upcoming(1, 2)[0] ?? null) : null
    function eventWhen(ev) {
        const start = CalendarEvents.startOf(ev), end = CalendarEvents.endOf(ev);
        if (start <= now) return ev.allDay ? "Today · all day" : "Now · until " + Qt.formatTime(end, "HH:mm");
        const days = Math.round((new Date(start).setHours(0, 0, 0, 0) - new Date(now).setHours(0, 0, 0, 0)) / 86400000);
        const day = days === 0 ? "Today" : days === 1 ? "Tomorrow" : Qt.locale().toString(start, "dddd");
        return ev.allDay ? day + " · all day" : day + " " + Qt.formatTime(start, "HH:mm");
    }

    ShaderEffectSource {
        id: behind
        anchors.fill: parent
        visible: false
        sourceItem: root.backdrop
        live: true
        sourceRect: {
            root.moveKey; root.width; root.height;
            if (!root.backdrop) return Qt.rect(0, 0, 0, 0);
            const p = root.mapToItem(root.backdrop, 0, 0);
            return Qt.rect(p.x, p.y, root.width, root.height);
        }
    }
    Rectangle { id: shape; anchors.fill: parent; radius: Theme.s(24 * root.k); visible: false; layer.enabled: true }
    MultiEffect {
        anchors.fill: parent
        visible: root.backdrop !== null
        source: behind
        blurEnabled: true; blur: 1; blurMax: 48
        saturation: 0.2
        maskEnabled: true; maskSource: shape
    }
    Rectangle {
        anchors.fill: parent
        radius: shape.radius
        color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, root.backdrop ? 0.4 : 0.55)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.12)
    }

    Column {
        id: content
        x: root.pad; y: root.pad
        width: root.width - root.pad * 2
        spacing: Theme.s(4 * root.k)

        Label {
            text: Qt.formatTime(root.now, "HH:mm")
            color: Theme.textHi; font.pixelSize: Theme.s(76 * root.k); font.weight: Font.Light; font.letterSpacing: -Theme.s(2 * root.k)
            renderType: Text.QtRendering
        }
        Label { visible: root.cfg.showDate; text: Qt.locale().toString(root.now, "dddd, d MMMM"); color: Theme.text; font.pixelSize: Theme.s(17 * root.k) }
        // Cuánto va del día
        Item { width: 1; height: Theme.s(8 * root.k) }
        Rectangle {
            width: parent.width; height: Theme.s(5 * root.k); radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.12)
            Rectangle {
                height: parent.height; radius: parent.radius; color: Theme.primary
                width: parent.width * (root.now.getHours() * 60 + root.now.getMinutes()) / 1440
            }
        }
        Item { width: 1; height: Theme.s(10 * root.k); visible: weatherRow.visible || eventRow.visible }
        Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.1); visible: weatherRow.visible || eventRow.visible }
        Item { width: 1; height: Theme.s(8 * root.k); visible: weatherRow.visible || eventRow.visible }

        Item {
            id: weatherRow
            visible: root.cfg.showWeather && Weather.ready
            width: parent.width; height: Theme.s(28 * root.k)
            Row {
                spacing: Theme.s(10 * root.k)
                anchors.verticalCenter: parent.verticalCenter
                Icon { text: Weather.icon; fill: true; size: Theme.s(22 * root.k); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
                Label { text: Weather.temperature + " °C · " + Weather.description; color: Theme.textHi; font.pixelSize: Theme.s(15 * root.k)
                    anchors.verticalCenter: parent.verticalCenter }
            }
            Label {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: Weather.daily.length > 0
                text: Weather.daily.length ? `↑${Math.round(Weather.daily[0].max)}° ↓${Math.round(Weather.daily[0].min)}°` : ""
                color: Theme.textDim; font.pixelSize: Theme.s(14 * root.k)
            }
        }
        Row {
            id: eventRow
            visible: root.nextEvent !== null
            spacing: Theme.s(10 * root.k)
            topPadding: weatherRow.visible ? Theme.s(4 * root.k) : 0
            Rectangle { width: Theme.s(4 * root.k); height: evCol.height; radius: width / 2
                color: root.nextEvent ? CalendarEvents.colorOf(root.nextEvent) : Theme.secondary }
            Column {
                id: evCol
                width: content.width - Theme.s(14 * root.k)
                Label { width: parent.width; text: root.nextEvent ? CalendarEvents.titleOf(root.nextEvent) : ""
                    color: Theme.textHi; font.pixelSize: Theme.s(15 * root.k); font.weight: Font.Medium }
                Label { text: root.nextEvent ? root.eventWhen(root.nextEvent) : ""; color: Theme.textDim; font.pixelSize: Theme.s(13 * root.k) }
            }
        }
    }
}
