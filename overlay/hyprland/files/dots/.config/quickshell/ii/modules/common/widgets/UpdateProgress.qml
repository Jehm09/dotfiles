import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Loader de `setup update system --background`: paso actual, última línea del log, tiempo
// y la cuenta regresiva de apagado/reinicio con su botón para cancelar. Lo usan Settings → Update
// y la pantalla de sesión. Visible solo mientras SystemUpdates.busy.
ColumnLayout {
    id: root
    visible: SystemUpdates.busy
    spacing: 8

    readonly property string then: SystemUpdates.lastRun?.state === "running" || SystemUpdates.powerPending
        ? (SystemUpdates.lastRun?.then ?? "") : SystemUpdates.pendingThen
    readonly property string powerLabel: then === "windows" ? Translation.tr("Rebooting into Windows")
        : then === "reboot" ? Translation.tr("Rebooting") : Translation.tr("Shutting down")
    readonly property string cancelLabel: then === "windows" ? Translation.tr("Don't reboot into Windows")
        : then === "reboot" ? Translation.tr("Don't reboot") : Translation.tr("Don't shut down")
    property int elapsed: 0
    // Pasos de esta corrida (los escribe system-update.sh) y en cuál va.
    readonly property var steps: SystemUpdates.lastRun?.state === "running" ? (SystemUpdates.lastRun?.steps ?? []) : []
    readonly property int stepIndex: steps.indexOf(SystemUpdates.currentStep)
    readonly property var stepLabels: ({
        "Preflight": Translation.tr("Preparing"),
        "Arch news": Translation.tr("Reading Arch news"),
        "Upgrade repo packages": Translation.tr("Updating official packages"),
        "Upgrade AUR packages": Translation.tr("Updating AUR packages"),
        "Check quickshell": Translation.tr("Checking the shell"),
        "Check Secure Boot": Translation.tr("Checking Secure Boot")
    })

    function formatElapsed(seconds) {
        const m = Math.floor(seconds / 60);
        const s = seconds % 60;
        return m > 0 ? `${m} min ${s} s` : `${s} s`;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible
        triggeredOnStart: true
        onTriggered: {
            const started = Date.parse(SystemUpdates.lastRun?.started ?? "");
            root.elapsed = SystemUpdates.running && !isNaN(started) ? Math.max(0, Math.floor((Date.now() - started) / 1000)) : 0;
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 14

        // Sin lista de pasos todavía (arrancando o apagando): el indicador que cambia de forma.
        MaterialLoadingIndicator {
            visible: root.steps.length === 0
            Layout.alignment: Qt.AlignVCenter
            implicitSize: 44
            loading: root.visible && visible
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colOnLayer1
                text: SystemUpdates.powerPending
                    ? Translation.tr("%1 in %2 s").arg(root.powerLabel).arg(SystemUpdates.powerSecondsLeft)
                    : Translation.tr("Updating the system…")
            }
            StyledText {
                Layout.fillWidth: true
                color: Appearance.colors.colSubtext
                wrapMode: Text.WordWrap
                text: {
                    if (SystemUpdates.powerPending) return SystemUpdates.lastRun?.message ?? "";
                    if (!SystemUpdates.running) return Translation.tr("Starting…");
                    let line = root.steps.length > 0
                        ? Translation.tr("Step %1 of %2 · %3").arg(root.stepIndex + 1).arg(root.steps.length).arg(root.formatElapsed(root.elapsed))
                        : Translation.tr("Step: %1 · %2").arg(SystemUpdates.currentStep).arg(root.formatElapsed(root.elapsed));
                    if (root.then && !SystemUpdates.powerCancelled)
                        line += "\n" + Translation.tr("%1 when it finishes (only if it succeeds)").arg(root.powerLabel);
                    return line;
                }
            }
        }
    }

    // Barra ondulada (Material 3 Expressive) con el avance por pasos: llega a la mitad del paso en curso.
    WavyProgressBar {
        Layout.fillWidth: true
        visible: root.steps.length > 0 && !SystemUpdates.powerPending
        value: root.steps.length > 0 ? (Math.max(0, root.stepIndex) + 0.5) / root.steps.length : 0
    }

    // Lista de pasos, como los asistentes del celular: hecho, en curso (girando) y pendiente.
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.steps.length > 0 && !SystemUpdates.powerPending
        spacing: 0
        Repeater {
            model: root.steps
            delegate: RowLayout {
                id: stepRow
                required property string modelData
                required property int index
                readonly property bool done: index < root.stepIndex
                readonly property bool current: index === root.stepIndex
                Layout.fillWidth: true
                spacing: 12

                // Marcador del paso (formas dibujadas, nítidas a cualquier escala) y la línea al siguiente.
                // Hecho y pendiente son círculos; el actual es el indicador girando. Son elementos
                // distintos: así el ✓ nunca aparece girando ni a medio rellenar.
                Item {
                    implicitWidth: 24
                    implicitHeight: 32
                    Rectangle {
                        visible: stepRow.index < root.steps.length - 1
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            top: parent.verticalCenter
                            topMargin: 12
                        }
                        width: 2
                        height: 32 - 24
                        radius: 1
                        color: stepRow.done ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
                    }
                    Rectangle {
                        visible: stepRow.done
                        anchors.centerIn: parent
                        width: 20
                        height: 20
                        radius: 10
                        color: Appearance.colors.colPrimary
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "check"
                            iconSize: 15
                            fill: 1 // trazo más grueso; desde el inicio, sin animar el relleno
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                    SpinningMaterialSymbol {
                        visible: stepRow.current
                        anchors.centerIn: parent
                        text: "progress_activity"
                        spinning: stepRow.current
                        iconSize: 22
                        color: Appearance.colors.colPrimary
                    }
                    Rectangle {
                        visible: !stepRow.done && !stepRow.current
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        radius: 9
                        color: "transparent"
                        border.width: 2
                        border.color: Appearance.colors.colOutlineVariant
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.stepLabels[stepRow.modelData] ?? stepRow.modelData
                    font.weight: stepRow.current ? Font.DemiBold : Font.Normal
                    color: stepRow.done || stepRow.current ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: SystemUpdates.running && SystemUpdates.logTail !== ""
        text: SystemUpdates.logTail
        elide: Text.ElideRight
        maximumLineCount: 1
        font.family: Appearance.font.family.monospace
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }

    StyledIndeterminateProgressBar {
        Layout.fillWidth: true
        visible: root.steps.length === 0 && !SystemUpdates.powerPending
    }

    RowLayout {
        Layout.alignment: Qt.AlignRight
        spacing: 8

        RippleButtonWithIcon {
            visible: !!SystemUpdates.lastRun?.log && SystemUpdates.running
            buttonRadius: Appearance.rounding.small
            materialIcon: "description"
            mainText: Translation.tr("Open log")
            onClicked: SystemUpdates.openLog()
        }
        RippleButtonWithIcon {
            visible: !!root.then && !SystemUpdates.powerCancelled
            buttonRadius: Appearance.rounding.small
            colBackground: Appearance.colors.colPrimaryContainer
            materialIcon: "cancel"
            mainText: root.cancelLabel
            onClicked: SystemUpdates.cancelPower()
        }
    }
}
