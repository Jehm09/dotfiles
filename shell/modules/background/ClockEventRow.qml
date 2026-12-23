import QtQuick
import qs.common
import qs.common.widgets

// Una fila del evento del reloj Glass: barra de color, título y cuándo.
Row {
    id: root
    property var data_: null
    property real k: 1
    spacing: Theme.s(10 * k)
    Rectangle { width: Theme.s(4 * root.k); height: col.height; radius: width / 2; color: root.data_?.tone ?? Theme.secondary }
    Column {
        id: col
        width: root.width - Theme.s(14 * root.k)
        Label { width: parent.width; text: root.data_?.title ?? ""; color: Theme.textHi; font.pixelSize: Theme.s(15 * root.k); font.weight: Font.Medium }
        Label { text: root.data_?.when ?? ""; color: Theme.textDim; font.pixelSize: Theme.s(13 * root.k) }
    }
}
