pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Notice with sound when a USB device is plugged or unplugged. KDE's kded6 used to do it (with its icon), only when
// some KDE app like Dolphin started it: that module is turned off at startup so there aren't two notices.
// `shellctl usb-watch` reads udev and prints "add|remove<TAB>name" (hubs and quick repeats already filtered).
Singleton {
    id: root

    function start() {
        // kded (KF6) reads this from kded5rc, not kded6rc (kded.cpp: openConfig("kded5rc"))
        Quickshell.execDetached(["kwriteconfig6", "--file", "kded5rc", "--group", "Module-devicenotifications", "--key", "autoload", "false"]);
        // If kded6 is already running, unload the module (--auto-start=no: doesn't start it if it isn't)
        Quickshell.execDetached(["busctl", "--user", "--auto-start=no", "call", "org.kde.kded6", "/kded", "org.kde.kded6", "unloadModule", "s", "devicenotifications"]);
    }

    function handle(line) {
        const [action, name] = line.split("\t");
        const added = action === "add";
        // Notifs picks the sound per Settings (System sounds → Device, the USB app and Do not disturb)
        Quickshell.execDetached(["notify-send", "-a", "USB", "-i", "drive-removable-media-usb", "-h", `string:x-shell-event:${added ? "device" : "device-off"}`,
            added ? "USB device connected" : "USB device disconnected", name || "USB device"]);
    }

    Process {
        id: monitor
        running: true
        command: [Paths.shellctl, "usb-watch"]
        stdout: SplitParser { onRead: line => root.handle(line) }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 3000; onTriggered: monitor.running = true }
}
