import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// Botón de la columna izquierda del selector (carpetas rápidas y "Apply to")
RippleButton {
    id: sideButton
    property string symbol
    property string label
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    buttonRadius: height / 2
    implicitHeight: 38

    contentItem: RowLayout {
        MaterialSymbol {
            color: sideButton.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
            iconSize: Appearance.font.pixelSize.larger
            text: sideButton.symbol
            fill: sideButton.toggled ? 1 : 0
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight
            color: sideButton.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
            text: sideButton.label
        }
    }
}
