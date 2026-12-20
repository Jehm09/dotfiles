import QtQuick
import qs.common
import qs.services
import qs.modules.media

// Tarjeta de música (estilo en Settings → Interface → Music player); se pliega cuando no hay nada sonando.
Item {
    id: root
    readonly property bool show: !!Media.player

    implicitHeight: show ? card.implicitHeight : 0
    opacity: show ? 1 : 0
    visible: implicitHeight > 0
    clip: true
    Behavior on implicitHeight { Anim { duration: 400 } }
    Behavior on opacity { NumberAnimation { duration: 250 } }

    PlayerCard {
        id: card
        width: root.width
        style: Config.options.media.sidebarStyle
        active: root.show && GlobalState.sidebarOpen
    }
}
