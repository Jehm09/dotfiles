import QtQuick

// A long list handed over in slices, one per frame or so: built whole, its rows froze the window (155 ms in Keybinds).
// `items` keeps the same objects, so a ScriptModel only creates the new rows.
QtObject {
    id: root
    property var source: []
    property int step: 8
    property int built: step
    readonly property var items: source.slice(0, built)
    readonly property Timer feeder: Timer {
        interval: 12; repeat: true
        running: root.built < root.source.length
        onTriggered: root.built += root.step
    }
}
