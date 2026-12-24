import QtQuick
import qs.common
import qs.common.widgets

// Settings title bar button (minimize, maximize, close).
BarButton {
    id: wb
    property string icon
    property bool danger: false
    implicitWidth: Theme.s(34); implicitHeight: Theme.s(30)
    baseColor: danger && hovered ? Theme.error : "transparent"
    Icon { text: wb.icon; size: Theme.s(18); color: wb.danger && wb.hovered ? Theme.textOnError : Theme.textDim }
}
