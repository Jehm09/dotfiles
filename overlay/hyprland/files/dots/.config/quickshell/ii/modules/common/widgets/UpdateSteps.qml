import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

/**
 * Avance de una actualización por pasos: barra ondulada y la lista de pasos (hecho ✓, en curso girando,
 * pendiente). La usan la actualización de paquetes (UpdateProgress) y la del shell (Settings → Update).
 */
ColumnLayout {
    id: root
    property var steps: []          // nombres de los pasos, en orden (los escribe el script)
    property int stepIndex: -1      // paso en curso
    property var stepLabels: ({})   // nombre del script -> texto para mostrar
    spacing: 8

    // Barra ondulada (Material 3 Expressive) con el avance por pasos: llega a la mitad del paso en curso.
    WavyProgressBar {
        Layout.fillWidth: true
        visible: root.steps.length > 0
        value: root.steps.length > 0 ? (Math.max(0, root.stepIndex) + 0.5) / root.steps.length : 0
    }

    // Lista de pasos, como los asistentes del celular: hecho, en curso (girando) y pendiente.
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.steps.length > 0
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
}
