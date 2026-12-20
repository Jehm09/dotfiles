import QtQuick

// Barra de título: apretar y arrastrar mueve la ventana, como Super + clic izquierdo. Se lo pide al compositor
// (xdg_toplevel.move); va debajo de los botones de la barra para que esos sigan recibiendo el clic.
MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton
    onPressed: Window.window?.startSystemMove()
}
