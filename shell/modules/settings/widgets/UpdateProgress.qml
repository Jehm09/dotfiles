pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Avance de `setup update system --background`: título, paso y tiempo, barra, lista de pasos (hecho,
// en curso, pendiente), última línea del log y la cuenta regresiva de apagado/reinicio con su botón para
// cancelar. Solo se ve mientras Updates.busy.
Rectangle {
    id: root
    visible: Updates.busy
    width: parent?.width ?? 0
    implicitHeight: column.implicitHeight + Theme.s(32)
    radius: Theme.radiusCard
    color: Theme.layer2
    border.width: 1
    border.color: Theme.line

    readonly property string then: Updates.lastRun?.state === "running" || Updates.powerPending ? (Updates.lastRun?.then ?? "") : Updates.pendingThen
    readonly property string powerLabel: then === "windows" ? "Rebooting into Windows" : then === "reboot" ? "Rebooting" : "Shutting down"
    readonly property string cancelLabel: then === "windows" ? "Don't reboot into Windows" : then === "reboot" ? "Don't reboot" : "Don't shut down"
    readonly property var labels: ({
        "Preflight": "Preparing",
        "Arch news": "Reading Arch news",
        "Upgrade repo packages": "Updating official packages",
        "Upgrade AUR packages": "Updating AUR packages",
        "Check quickshell": "Checking Quickshell",
        "Check Secure Boot": "Checking Secure Boot"
    })
    readonly property var steps: Updates.steps
    readonly property int stepIndex: Updates.stepIndex

    property int elapsed: 0
    Timer {
        interval: 1000; repeat: true; running: root.visible; triggeredOnStart: true
        onTriggered: {
            const started = Date.parse(Updates.lastRun?.started ?? "");
            root.elapsed = Updates.running && !isNaN(started) ? Math.max(0, Math.floor((Date.now() - started) / 1000)) : 0;
        }
    }
    function formatElapsed(s) { const m = Math.floor(s / 60); return m > 0 ? `${m} min ${s % 60} s` : `${s} s`; }

    Column {
        id: column
        x: Theme.s(16); y: Theme.s(16)
        width: parent.width - Theme.s(32)
        spacing: Theme.s(12)

        Row {
            width: parent.width
            spacing: Theme.s(12)
            Icon {
                id: spinner
                anchors.verticalCenter: parent.verticalCenter
                text: Updates.powerPending ? "power_settings_new" : "progress_activity"
                size: Theme.s(26); color: Theme.primary
                RotationAnimation on rotation { running: root.visible && !Updates.powerPending; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
            }
            Column {
                width: parent.width - spinner.width - parent.spacing
                spacing: Theme.s(2)
                Label {
                    width: parent.width
                    text: Updates.powerPending ? `${root.powerLabel} in ${Updates.powerSecondsLeft} s` : "Updating the system…"
                    color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.Medium
                }
                Label {
                    width: parent.width
                    wrapMode: Text.WordWrap; elide: Text.ElideNone
                    color: Theme.textDim
                    text: {
                        if (Updates.powerPending) return Updates.lastRun?.message ?? "";
                        if (!Updates.running) return "Starting…";
                        let line = root.steps.length > 0 ? `Step ${root.stepIndex + 1} of ${root.steps.length} · ${root.formatElapsed(root.elapsed)}`
                                                         : `${Updates.currentStep} · ${root.formatElapsed(root.elapsed)}`;
                        if (root.then && !Updates.powerCancelled) line += `\n${root.powerLabel} when it finishes (only if it succeeds)`;
                        return line;
                    }
                }
            }
        }

        // Avance por pasos: llega a la mitad del paso en curso. Sin pasos todavía, indeterminada
        ProgressBar {
            visible: !Updates.powerPending
            width: parent.width
            indeterminate: root.steps.length === 0
            value: root.steps.length > 0 ? (Math.max(0, root.stepIndex) + 0.5) / root.steps.length : 0
        }

        Column {
            visible: root.steps.length > 0 && !Updates.powerPending
            width: parent.width
            Repeater {
                model: root.steps
                delegate: Item {
                    id: step
                    required property string modelData
                    required property int index
                    readonly property bool done: index < root.stepIndex
                    readonly property bool current: index === root.stepIndex
                    width: parent.width
                    height: Theme.s(30)
                    // Línea hacia el paso siguiente
                    Rectangle {
                        visible: step.index < root.steps.length - 1
                        x: Theme.s(10) - width / 2; y: Theme.s(15) + Theme.s(9)
                        width: Theme.s(2); height: Theme.s(30) - Theme.s(18)
                        radius: width / 2
                        color: step.done ? Theme.primary : Theme.outlineDim
                    }
                    Item {
                        id: marker
                        width: Theme.s(20); height: Theme.s(20)
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            visible: step.done
                            anchors.fill: parent; radius: width / 2
                            color: Theme.primary
                            Icon { anchors.centerIn: parent; text: "check"; size: Theme.s(14); fill: true; color: Theme.onPrimary }
                        }
                        Icon {
                            visible: step.current
                            anchors.centerIn: parent
                            text: "progress_activity"; size: Theme.s(20); color: Theme.primary
                            RotationAnimation on rotation { running: step.current; from: 0; to: 360; duration: 1000; loops: Animation.Infinite }
                        }
                        Rectangle {
                            visible: !step.done && !step.current
                            anchors.centerIn: parent
                            width: Theme.s(16); height: width; radius: width / 2
                            color: "transparent"; border.width: Theme.s(2); border.color: Theme.outlineDim
                        }
                    }
                    Label {
                        anchors { left: marker.right; leftMargin: Theme.s(12); right: parent.right; verticalCenter: parent.verticalCenter }
                        text: root.labels[step.modelData] ?? step.modelData
                        font.weight: step.current ? Font.DemiBold : Font.Normal
                        color: step.done || step.current ? Theme.text : Theme.textDim
                    }
                }
            }
        }

        Label {
            visible: Updates.running && Updates.logTail !== ""
            width: parent.width
            text: Updates.logTail
            font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5)
            color: Theme.textDim
        }

        Row {
            anchors.right: parent.right
            spacing: Theme.s(8)
            BarButton {
                visible: !!Updates.lastRun?.log && Updates.running
                implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer3
                onClicked: Updates.openLog()
                Icon { text: "description"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                Label { text: "Open log"; anchors.verticalCenter: parent.verticalCenter }
            }
            BarButton {
                visible: !!root.then && !Updates.powerCancelled
                implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.primaryContainer
                onClicked: Updates.cancelPower()
                Icon { text: "cancel"; size: Theme.s(16); color: Theme.onPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                Label { text: root.cancelLabel; color: Theme.onPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
