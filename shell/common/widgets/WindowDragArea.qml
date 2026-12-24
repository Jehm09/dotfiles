import QtQuick

// Title bar: press and drag moves the window, like Super + left click. Asks the compositor
// (xdg_toplevel.move); goes below the bar buttons so they still get the click.
MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton
    onPressed: Window.window?.startSystemMove()
}
