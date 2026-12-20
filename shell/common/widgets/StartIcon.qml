import QtQuick
import qs.common

// Ícono del botón de inicio (Settings → Bar → Start button): logo de Arch, imagen propia o un símbolo.
// Lo usan la barra y la tecla Super en Keybinds, así siempre coinciden.
Item {
    id: root
    property real size: Theme.s(17)
    property color color: Theme.primary
    readonly property string kind: Config.options.bar.startIcon
    readonly property bool custom: kind.startsWith("/")
    implicitWidth: size
    implicitHeight: size

    Text {
        visible: root.kind === "arch"
        anchors.centerIn: parent
        text: String.fromCodePoint(0xf303)
        font.family: Theme.fontMono
        font.pixelSize: root.size
        color: root.color
    }
    Image {
        visible: root.custom
        anchors.centerIn: parent
        source: root.custom ? "file://" + root.kind : ""
        width: root.size + 1; height: width
        sourceSize: Qt.size(width * 2, height * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true; mipmap: true
    }
    Icon {
        visible: root.kind !== "arch" && !root.custom
        anchors.centerIn: parent
        text: ({ spark: "auto_awesome", dot: "circle", grid: "apps" })[root.kind] ?? "auto_awesome"
        fill: true
        size: root.size
        color: root.color
    }
}
