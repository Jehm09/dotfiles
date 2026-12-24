import QtQuick
import QtQuick.Effects
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// The clock widget as set in Settings → Background: wavy hands or digital (here), or the Stacked / Glass /
// Words styles (their own files). Drawn by the desktop and the lock screen, which starts from the
// same position.
Item {
    id: root
    readonly property var cfg: Config.options.background.clock
    readonly property bool cookie: cfg.style !== "digital" && !(cfg.style in others)
    readonly property bool classic: cookie || cfg.style === "digital"
    readonly property var others: ({ stacked: stackedC, glass: glassC, words: wordsC })
    readonly property real k: Math.max(0.5, Math.min(2, cfg.size ?? 1))
    property string screenName: ""
    property real appear: 1
    // What's behind it (the desktop wallpaper), for the Glass style's glass
    property Item backdrop: null

    // Is it shown on this monitor's desktop? And where, inside an areaW × areaH area
    readonly property bool onDesktop: cfg.enable && (cfg.screen === "all" || screenName === (cfg.screen || Screens.mainName))
    readonly property var savedPos: cfg.positions?.[screenName] ?? [cfg.x, cfg.y]
    function desktopX(areaW) { return savedPos[0] >= 0 ? Math.min(savedPos[0], areaW - width) : areaW - width - Theme.s(60); }
    function desktopY(areaH) { return savedPos[1] >= 0 ? Math.min(savedPos[1], areaH - height) : Theme.s(60) + Theme.s(Config.options.bar.height); }

    width: column.width
    height: column.height

    Component { id: stackedC; ClockStacked { cfg: root.cfg; now: clock.date; k: root.k } }
    Component { id: wordsC; ClockWords { cfg: root.cfg; now: clock.date; k: root.k } }
    Component { id: glassC; ClockGlass { cfg: root.cfg; now: clock.date; k: root.k; backdrop: root.backdrop; moveKey: root.x + "," + root.y } }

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

        Loader {
            active: !root.classic
            visible: active
            sourceComponent: root.others[root.cfg.style] ?? null
        }

        // Only the chosen style exists: hidden, the second hand kept animating and redrew the desktop every second
        Loader {
            active: root.cookie
            visible: active
            anchors.horizontalCenter: parent.horizontalCenter
            sourceComponent: CookieClock {
                size: Theme.s(230 * root.k)
                sides: root.cfg.sides
                showSeconds: root.cfg.showSeconds
                appear: root.appear
            }
        }

        Loader {
            active: root.classic
            visible: active
            anchors.horizontalCenter: parent.horizontalCenter
            sourceComponent: Column {
                spacing: Theme.s(2 * root.k)
                // Changes are animated
                RollingTime {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(clock.date, "HH:mm")
                    color: Theme.textHi
                    pixelSize: Theme.s((root.cookie ? 52 : 96) * root.k)
                    weight: Font.Light
                    letterSpacing: -Theme.s(1)
                }
                SwapText {
                    visible: root.cfg.showDate
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.locale().toString(clock.date, "dddd, d MMMM")
                    color: Theme.text
                    pixelSize: Theme.s((root.cookie ? 16 : 22) * root.k)
                }
                Row {
                    visible: root.cfg.showWeather && Weather.ready
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.s(6 * root.k)
                    topPadding: Theme.s(4 * root.k)
                    WeatherSwap { name: Weather.icon; size: Theme.s(18 * root.k); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
                    CountText { value: Weather.temperature; format: "%1°C ·"; color: Theme.textDim; font.pixelSize: Theme.s(13 * root.k)
                        anchors.verticalCenter: parent.verticalCenter }
                    SwapText { text: Weather.description; color: Theme.textDim; pixelSize: Theme.s(13 * root.k); anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
    }
}
