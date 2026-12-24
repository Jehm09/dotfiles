pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common

// "Keep awake". Besides the idle-inhibit protocol it writes idle.inhibit to states.json, which is what
// `shellctl idle` (tools/shellctl/src/idle.rs) actually reads since Hyprland 0.56.
Singleton {
    id: root
    property bool inhibit: false

    function toggle() {
        inhibit = !inhibit;
        Quickshell.execDetached(["python3", "-c",
            "import json,sys,os;p=sys.argv[1];d=json.load(open(p)) if os.path.exists(p) else {};d.setdefault('idle',{})['inhibit']=sys.argv[2]=='1';json.dump(d,open(p,'w'),indent=2)",
            Paths.statesJson, inhibit ? "1" : "0"]);
    }

    FileView {
        path: Paths.statesJson
        onLoaded: { try { root.inhibit = JSON.parse(text()).idle?.inhibit === true; } catch (e) {} }
    }

    // The invisible window that holds the inhibitor only exists while active: every window has its
    // own GL context (~25-30 MB with NVIDIA)
    LazyLoader {
        active: root.inhibit
        IdleInhibitor {
            enabled: true
            window: PanelWindow {
                implicitWidth: 0
                implicitHeight: 0
                color: "transparent"
                anchors { right: true; bottom: true }
                mask: Region {}
            }
        }
    }
}
