import QtQuick

// `done` once the window has drawn its first frame. Building a panel takes tens of ms: an entrance animation started
// before that loses its first part, a different amount each time.
Item {
    id: root
    property bool done: false
    Connections {
        target: root.Window.window
        enabled: !root.done
        function onFrameSwapped() { root.done = true; }
    }
    Timer { interval: 300; running: !root.done; onTriggered: root.done = true }     // just in case nothing gets drawn
}
