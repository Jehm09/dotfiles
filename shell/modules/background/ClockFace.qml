import QtQuick
import QtQuick.Effects
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// El widget del reloj tal como está en Settings → Background (agujas onduladas o digital, hora, fecha
// y clima). Lo dibujan el escritorio y la pantalla de bloqueo, que parte de la misma posición.
Item {
    id: root
    readonly property var cfg: Config.options.background.clock
    readonly property bool cookie: cfg.style !== "digital"
    property string screenName: ""
    property real appear: 1

    // ¿Se ve en el escritorio de este monitor? Y dónde, dentro de un área de areaW × areaH
    readonly property bool onDesktop: cfg.enable && (cfg.screen === "all" || screenName === (cfg.screen || Screens.mainName))
    readonly property var savedPos: cfg.positions?.[screenName] ?? [cfg.x, cfg.y]
    function desktopX(areaW) { return savedPos[0] >= 0 ? Math.min(savedPos[0], areaW - width) : areaW - width - Theme.s(60); }
    function desktopY(areaH) { return savedPos[1] >= 0 ? Math.min(savedPos[1], areaH - height) : Theme.s(60) + Theme.s(Config.options.bar.height); }

    width: column.width
    height: column.height

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Column {
        id: column
        spacing: Theme.s(14)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowBlur: 0.8
            shadowVerticalOffset: Theme.s(2)
        }

        CookieClock {
            visible: root.cookie
            anchors.horizontalCenter: parent.horizontalCenter
            size: Theme.s(230)
            sides: root.cfg.sides
            showSeconds: root.cfg.showSeconds
            appear: root.appear
        }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Theme.s(2)
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(clock.date, "HH:mm")
                color: Theme.textHi
                font.pixelSize: Theme.s(root.cookie ? 52 : 96)
                font.weight: Font.Light
                font.letterSpacing: -Theme.s(1)
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.locale().toString(clock.date, "dddd, d MMMM")
                color: Theme.text
                font.pixelSize: Theme.s(root.cookie ? 16 : 22)
            }
            Row {
                visible: Weather.ready
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.s(6)
                topPadding: Theme.s(4)
                Icon { text: Weather.icon; fill: true; size: Theme.s(18); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
                Label { text: Weather.temperature + "°C · " + Weather.description; color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
