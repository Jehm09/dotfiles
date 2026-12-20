pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services

// Tarjeta de abajo del sidebar: calendario, tareas y temporizadores (como en end-4), con un selector
// arriba. Mantiene la altura del calendario para que no salte el resto del sidebar.
// Colapsada queda una sola línea (fecha, eventos, tareas, temporizador) y deja el lugar a las notificaciones.
Rectangle {
    id: root
    property int current: 0
    function reset() { current = 0; calendar.reset(); }

    radius: Theme.radiusCard
    color: Theme.layer2
    border.width: 1
    border.color: Theme.line
    // La manija de arriba la baja y la sube (arrastre o clic), en los dos estados; también un clic en el resumen. Se recuerda
    readonly property bool compact: Config.options.sidebar.bottomCompact
    function setCompact(v) { Config.options.sidebar.bottomCompact = v; }
    readonly property real fullHeight: switcher.y + switcher.height + calendar.implicitHeight
    implicitHeight: compact ? summary.y + summary.height : fullHeight
    Behavior on implicitHeight { Anim { duration: 300 } }
    clip: true

    // ---------- línea de resumen (colapsada) ----------
    readonly property string todayKey: Qt.formatDate(clock.date, "yyyy-MM-dd")
    readonly property int eventsToday: CalendarEvents.eventsOn(todayKey).length
    readonly property var holidaysToday: Holidays.on(todayKey)
    readonly property bool timerRunning: Timers.pomoRunning || Timers.swRunning
    function mmss(sec) { const m = Math.floor(sec / 60), x = Math.floor(sec % 60); return `${m}:${x < 10 ? "0" : ""}${x}`; }
    readonly property string timerText: Timers.pomoRunning ? mmss(Timers.pomoRemaining) : Timers.swRunning ? mmss(Timers.swElapsed / 1000) : ""

    Item {
        id: summary
        y: grip.height - Theme.s(2)
        width: parent.width; height: Theme.s(36)
        opacity: root.compact ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Row {
            anchors { left: parent.left; leftMargin: Theme.s(14); right: timerChip.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
            spacing: Theme.s(8)
            clip: true
            component Dot: Rectangle { width: Theme.s(3); height: width; radius: width / 2; color: Theme.outline; anchors.verticalCenter: parent?.verticalCenter }
            Label { text: Qt.formatDate(clock.date, "dddd, MMMM d"); color: Theme.textHi; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            Dot { visible: root.holidaysToday.length > 0 }
            Label { visible: root.holidaysToday.length > 0; text: root.holidaysToday[0] ?? ""; color: Theme.error; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
            Dot { visible: root.eventsToday > 0 }
            Label { visible: root.eventsToday > 0; text: root.eventsToday + (root.eventsToday === 1 ? " event" : " events"); color: Theme.textDim; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
            Dot {}
            Label { text: Todo.pending + (Todo.pending === 1 ? " task" : " tasks"); color: Theme.textDim; font.pixelSize: Theme.s(12.5); anchors.verticalCenter: parent.verticalCenter }
        }
        // Temporizador corriendo
        Rectangle {
            id: timerChip
            anchors { right: parent.right; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
            width: root.timerRunning ? timerRow.implicitWidth + Theme.s(16) : 0; height: Theme.s(26)
            visible: root.timerRunning
            radius: height / 2
            color: Theme.primaryContainer
            Row {
                id: timerRow
                anchors.centerIn: parent
                spacing: Theme.s(4)
                Icon { text: "timer"; size: Theme.s(14); fill: true; color: Theme.textOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                Label { text: root.timerText; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); color: Theme.textOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
            }
        }
        TapHandler { onTapped: root.setCompact(false) }
        DragHandler {
            target: null; xAxis.enabled: false
            onActiveChanged: if (!active && translation.y < -Theme.s(20)) root.setCompact(false)
        }
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }

    Item {
        id: grip
        width: Theme.s(60); height: Theme.s(14)
        anchors.horizontalCenter: parent.horizontalCenter
        z: 1
        Rectangle {
            anchors.centerIn: parent
            width: Theme.s(36); height: Theme.s(4); radius: height / 2
            color: gripHover.hovered || drag.active ? Theme.textDim : Theme.outline
        }
        HoverHandler { id: gripHover; cursorShape: Qt.SizeVerCursor }
        TapHandler { onTapped: root.setCompact(!root.compact) }
        DragHandler {
            id: drag
            target: null
            yAxis.enabled: true; xAxis.enabled: false
            onActiveChanged: if (!active) {
                if (!root.compact && translation.y > Theme.s(30)) root.setCompact(true);
                else if (root.compact && translation.y < -Theme.s(20)) root.setCompact(false);
            }
        }
    }

    readonly property var pages: [
        { icon: "calendar_month", text: "Calendar" },
        { icon: "checklist", text: Todo.pending > 0 ? `To do · ${Todo.pending}` : "To do" },
        { icon: "timer", text: "Timer" }
    ]

    // Selector segmentado
    Rectangle {
        id: switcher
        x: Theme.s(8); y: grip.height
        opacity: root.compact ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        width: parent.width - Theme.s(16); height: Theme.s(30)
        radius: Theme.radiusControl
        color: Theme.layer1
        Rectangle {
            width: parent.width / 3 - Theme.s(4); height: parent.height - Theme.s(4)
            y: Theme.s(2)
            x: Theme.s(2) + root.current * parent.width / 3
            radius: Theme.radiusSmall
            color: Theme.layer4
            Behavior on x { Anim { duration: 280 } }
        }
        Row {
            anchors.fill: parent
            Repeater {
                model: root.pages
                delegate: Item {
                    required property var modelData
                    required property int index
                    width: switcher.width / 3; height: switcher.height
                    Row {
                        anchors.centerIn: parent
                        spacing: Theme.s(6)
                        Icon { text: modelData.icon; size: Theme.s(15); fill: index === root.current; color: index === root.current ? Theme.textHi : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: modelData.text; font.pixelSize: Theme.s(12); color: index === root.current ? Theme.textHi : Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
                        Rectangle {
                            visible: index === 2 && (Timers.pomoRunning || Timers.swRunning)
                            width: Theme.s(6); height: width; radius: width / 2; color: Theme.primary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.current = index }
                }
            }
        }
    }

    Item {
        id: pagesArea
        anchors { top: switcher.bottom; left: parent.left; right: parent.right }
        height: root.fullHeight - switcher.y - switcher.height
        opacity: root.compact ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        component Page: Item {
            required property int pageIndex
            width: pagesArea.width; height: pagesArea.height
            x: (pageIndex - root.current) * Theme.s(40)
            opacity: pageIndex === root.current ? 1 : 0
            visible: opacity > 0
            Behavior on x { Anim { duration: 300 } }
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
        Page { pageIndex: 0; CalendarCard { id: calendar; width: parent.width; color: "transparent"; border.width: 0 } }
        Page { pageIndex: 1; TodoList { anchors { fill: parent; margins: Theme.s(8) } } }
        Page { pageIndex: 2; TimerPanel { anchors { fill: parent; margins: Theme.s(8) } } }
    }
}
