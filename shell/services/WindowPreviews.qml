pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Last small picture of each window (address → grab), so the launcher shows it at once while the new capture
// arrives. Thumbnail-sized: keeping the full captures would hold tens of MB per window.
Singleton {
    id: root
    property var grabs: ({})
    function urlFor(address) { return grabs[address]?.url ?? ""; }
    // Doesn't notify on purpose: what's on screen already has the live capture
    function store(address, grab) { grabs[address] = grab; }

    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() {
            const alive = new Set(Hyprland.toplevels.values.map(t => t.address));
            for (const a of Object.keys(root.grabs)) if (!alive.has(a)) delete root.grabs[a];
        }
    }
}
