pragma Singleton
import QtQuick
import Quickshell
import qs.common

// Screenshots and recordings started from the game bar: closes it first, so it isn't in the capture.
Singleton {
    id: root
    readonly property string time: Math.floor(Recorder.seconds / 60) + ":" + String(Recorder.seconds % 60).padStart(2, "0")

    function run(action) {
        OverlayState.open = false;
        switch (action) {
        case "shotRegion": RegionTools.startAfterClose("copy"); break;
        case "recordRegion": RegionTools.startAfterClose("record"); break;
        case "shot": Quickshell.execDetached(["bash", "-c", "sleep 0.4; grim - | wl-copy"]); break;
        case "record": Quickshell.execDetached(["bash", "-c", 'sleep 0.4; exec "$1" --fullscreen', "_", Paths.scripts + "/videos/record.sh"]); break;
        case "folder": Qt.openUrlExternally("file://" + (IiConfig.data?.screenRecord?.savePath || Paths.home + "/Videos")); break;
        }
    }
}
