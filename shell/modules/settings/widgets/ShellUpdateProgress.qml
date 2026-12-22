import QtQuick
import qs.common
import qs.common.widgets
import qs.services

// Avance de la actualización del shell (scripts/system/shell-update.sh): título, paso y tiempo, barra, pasos
// (descargar y, si hace falta, compilar shellctl) y la última línea del log. Solo se ve mientras ShellRepo.pulling.
Rectangle {
    id: root
    visible: ShellRepo.pulling
    width: parent?.width ?? 0
    implicitHeight: column.implicitHeight + Theme.s(32)
    radius: Theme.radiusCard
    color: Theme.layer2
    border.width: 1
    border.color: Theme.line

    readonly property var run: ShellRepo.starting ? null : ShellRepo.run
    readonly property int count: (run?.commits || run?.expected || ShellRepo.behind) ?? 0
    readonly property var labels: ({
        download: { label: count > 0 ? `Downloading ${count} commit${count === 1 ? "" : "s"}` : "Downloading changes" },
        build: { label: "Building shellctl", hint: "its code changed · can take a few minutes" }
    })
    readonly property var steps: (run?.steps ?? ["download"]).map(s => labels[s] ?? { label: s })
    readonly property int stepIndex: run?.step ?? 0

    property int elapsed: 0
    Timer {
        interval: 1000; repeat: true; running: root.visible; triggeredOnStart: true
        onTriggered: root.elapsed = root.run?.started ? Math.max(0, Math.floor((Date.now() - root.run.started) / 1000)) : 0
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
            Spinner { id: spinner; anchors.verticalCenter: parent.verticalCenter; running: root.visible; size: Theme.s(26); color: Theme.primary }
            Column {
                width: parent.width - spinner.width - parent.spacing
                spacing: Theme.s(2)
                Label { text: "Updating the shell…"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.Medium }
                Label {
                    color: Theme.textDim
                    text: !root.run ? "Starting…" : `Step ${root.stepIndex + 1} of ${root.steps.length} · ${root.formatElapsed(root.elapsed)}`
                }
            }
        }
        // Llega a la mitad del paso en curso
        ProgressBar {
            width: parent.width
            indeterminate: !root.run
            value: (root.stepIndex + 0.5) / Math.max(1, root.steps.length)
        }
        StepList { width: parent.width; steps: root.steps; current: root.stepIndex }
        Label {
            visible: (root.run?.last ?? "") !== ""
            width: parent.width
            text: root.run?.last ?? ""
            elide: Text.ElideRight
            font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5)
            color: Theme.textDim
        }
    }
}
