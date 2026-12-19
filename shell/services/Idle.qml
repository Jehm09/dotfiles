pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common

// "Keep awake". Además del protocolo idle-inhibit escribe idle.inhibit en states.json, que es lo
// que de verdad lee `shellctl idle` (tools/shellctl/src/idle.rs) desde Hyprland 0.56.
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

    IdleInhibitor {
        enabled: root.inhibit
        window: PanelWindow {
            implicitWidth: 0
            implicitHeight: 0
            color: "transparent"
            anchors { right: true; bottom: true }
            mask: Region {}
        }
    }
}
