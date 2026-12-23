import QtQuick
import qs.common
import qs.common.widgets

// Título chico en mayúsculas que agrupa varias secciones (Disks → Health / Cleanup, Performance → Startup).
// El buscador de Settings lo indexa y lo resalta (isHeading).
Label {
    readonly property bool isHeading: true
    topPadding: Theme.s(6)
    font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8); font.capitalization: Font.AllUppercase
    color: Theme.textDim
}
