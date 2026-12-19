pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets

// Visor de imágenes (p. ej. del portapapeles): una ventana flotante por imagen ("Shell Image"; las reglas de
// Shortcuts.qml la hacen flotar y centrar). Se mueve con Super+arrastrar y se cierra con Esc, Super+Q o el botón.
// Solo muestra: no guarda nada (la imagen ya está decodificada en $XDG_RUNTIME_DIR, que vive en RAM).
Singleton {
    id: root
    property var paths: []
    function show(p) { if (p && !paths.includes(p)) paths = [...paths, p]; }
    function close(p) { paths = paths.filter(x => x !== p); }

    Variants {
        model: root.paths
        FloatingWindow {
            id: w
            required property string modelData
            readonly property var screenSize: Screens.focused ?? Screens.main
            // Tamaño real si cabe; si no, lo que entre en el 75 % de la pantalla
            readonly property real fit: pic.implicitWidth > 0
                ? Math.min(1, (screenSize?.width ?? 2560) * 0.75 / pic.implicitWidth, (screenSize?.height ?? 1440) * 0.75 / pic.implicitHeight) : 1
            title: "Shell Image"
            implicitWidth: Math.max(Theme.s(360), Math.round(pic.implicitWidth * fit))
            implicitHeight: Math.max(Theme.s(260), Math.round(pic.implicitHeight * fit))
            minimumSize: Qt.size(Theme.s(240), Theme.s(180))
            visible: true
            color: Theme.bg
            onClosed: root.close(w.modelData)

            Item {
                id: stage
                anchors.fill: parent
                clip: true
                focus: true
                Keys.onEscapePressed: root.close(w.modelData)
                property real zoom: 1
                function reset() { zoom = 1; pic.x = Qt.binding(() => (stage.width - pic.width) / 2); pic.y = Qt.binding(() => (stage.height - pic.height) / 2); }

                Image {
                    id: pic
                    source: "file://" + w.modelData
                    // Síncrona: la ventana nace con el tamaño de la imagen (ya está decodificada en RAM)
                    asynchronous: false
                    smooth: true
                    mipmap: true
                    fillMode: Image.PreserveAspectFit
                    // Ajustada a la ventana; la rueda acerca (hasta 8×) y arrastrar la mueve
                    readonly property real base: implicitWidth > 0 ? Math.min(stage.width / implicitWidth, stage.height / implicitHeight) : 1
                    width: implicitWidth * base * stage.zoom
                    height: implicitHeight * base * stage.zoom
                    x: (stage.width - width) / 2
                    y: (stage.height - height) / 2
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: e => {
                        const z = Math.max(1, Math.min(8, stage.zoom * (e.angleDelta.y > 0 ? 1.15 : 1 / 1.15)));
                        if (z === 1) { stage.reset(); return; }
                        // Acerca hacia el puntero
                        const px = e.x - pic.x, py = e.y - pic.y, k = z / stage.zoom;
                        stage.zoom = z;
                        pic.x = e.x - px * k;
                        pic.y = e.y - py * k;
                    }
                }
                DragHandler { target: stage.zoom > 1 ? pic : null; cursorShape: stage.zoom > 1 ? Qt.ClosedHandCursor : Qt.ArrowCursor }
                TapHandler { acceptedButtons: Qt.LeftButton; onDoubleTapped: stage.reset() }
                HoverHandler { id: hover }
            }

            // Barra que aparece al pasar el mouse
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.s(12) }
                width: bar.implicitWidth + Theme.s(12); height: Theme.s(40)
                radius: Theme.radiusCard
                color: Theme.layer1
                border.width: 1; border.color: Theme.line
                // Los botones tapan el HoverHandler de la imagen: la barra cuenta su propio hover
                opacity: hover.hovered || barHover.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
                HoverHandler { id: barHover }
                Row {
                    id: bar
                    anchors.centerIn: parent
                    spacing: Theme.s(4)
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: Theme.s(6); rightPadding: Theme.s(6)
                        text: `${pic.implicitWidth} × ${pic.implicitHeight}` + (stage.zoom > 1 ? ` · ${Math.round(stage.zoom * 100)}%` : "")
                        color: Theme.textDim; font.pixelSize: Theme.s(12)
                    }
                    BarButton {
                        implicitHeight: Theme.s(30); padding: Theme.s(9); baseColor: Theme.layer2
                        tooltip: "Copy the image"
                        Icon { text: "content_copy"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: Quickshell.execDetached(["bash", "-c", "wl-copy < \"$1\"", "_", w.modelData])
                    }
                    BarButton {
                        implicitHeight: Theme.s(30); padding: Theme.s(9); baseColor: Theme.layer2
                        tooltip: "Open in your image viewer"
                        Icon { text: "open_in_new"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: Quickshell.execDetached(["xdg-open", w.modelData])
                    }
                    BarButton {
                        implicitHeight: Theme.s(30); padding: Theme.s(9); baseColor: Theme.layer2
                        tooltip: "Close (Esc)"
                        Icon { text: "close"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter }
                        onClicked: root.close(w.modelData)
                    }
                }
            }
        }
    }
}
