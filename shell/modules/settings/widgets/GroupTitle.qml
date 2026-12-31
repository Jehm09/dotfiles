import QtQuick
import qs.common
import qs.common.widgets

// Small uppercase title grouping several sections (Disks → Health / Cleanup, Performance → Startup).
// Settings search indexes and highlights it (isHeading).
Label {
    readonly property bool isHeading: true
    readonly property string title: text      // its name in "On this page"
    topPadding: Theme.s(6)
    font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8); font.capitalization: Font.AllUppercase
    color: Theme.textDim
}
