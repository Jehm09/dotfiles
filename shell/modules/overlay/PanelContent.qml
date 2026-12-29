import QtQuick

// The content of a piece or of a game bar panel, by its id in OverlayState.catalog ("screen" only exists in the bar).
Loader {
    id: root
    property string panel: ""
    property bool inPiece: false
    sourceComponent: ({ crosshair: crosshair, stats: stats, floatingImage: image, resources: performance, recorder: capture,
        volumeMixer: sound, fpsLimiter: fps, notes: notes, screen: screen })[panel] ?? null

    Component { id: crosshair; Crosshair {} }
    Component { id: stats; Stats {} }
    Component { id: image; FloatingImage {} }
    Component { id: performance; PerformancePanel { inPiece: root.inPiece } }
    Component { id: capture; CapturePanel { inPiece: root.inPiece } }
    Component { id: sound; SoundPanel { inPiece: root.inPiece } }
    Component { id: fps; FpsPanel { inPiece: root.inPiece } }
    Component { id: notes; NotesPanel { inPiece: root.inPiece } }
    Component { id: screen; ScreenPanel {} }
}
