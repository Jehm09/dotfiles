import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * Botón redondo de refrescar para el título de un diálogo (Wi-Fi, Bluetooth): las flechas giran
 * mientras busca, en lugar de una barra de carga.
 */
RippleButton {
    id: root
    property bool spinning: false
    property string tooltip: ""

    implicitWidth: 36
    implicitHeight: 36
    buttonRadius: Appearance.rounding.full

    contentItem: Item {
        SpinningMaterialSymbol {
            anchors.centerIn: parent
            text: "refresh"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnSurfaceVariant
            spinning: root.spinning
        }
    }

    StyledToolTip {
        extraVisibleCondition: root.tooltip !== ""
        text: root.tooltip
    }
}
