import QtQuick

// `done` once the window draws steadily. Building a panel takes tens of ms and the frame after the first one another ~35 ms
// (measured in the sidebar, 2026-12-31): an entrance animation that starts before that skips its first part and looks like a jump.
Item {
    id: root
    property bool done: false
    property int steady: 0
    FrameAnimation {
        running: !root.done
        onTriggered: {
            root.steady = currentFrame > 1 && frameTime < 0.02 ? root.steady + 1 : 0;
            if (root.steady >= 2) root.done = true;
        }
    }
    Timer { interval: 200; running: !root.done; onTriggered: root.done = true }     // busy PC, or nothing gets drawn
}
