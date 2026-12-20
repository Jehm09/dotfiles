pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Aviso con sonido al conectar o desconectar un dispositivo USB. Antes lo hacía kded6 de KDE (con su ícono), solo cuando
// alguna app KDE como Dolphin lo arrancaba: al iniciar se le apaga ese módulo para que no salgan dos avisos.
// Lee los eventos de `udevadm monitor`: un bloque de líneas KEY=VALUE por evento, separados por una línea vacía.
Singleton {
    id: root
    property var lastShown: ({})

    function start() {
        // kded (KF6) lee esto de kded5rc, no de kded6rc (kded.cpp: openConfig("kded5rc"))
        Quickshell.execDetached(["kwriteconfig6", "--file", "kded5rc", "--group", "Module-devicenotifications", "--key", "autoload", "false"]);
        // Si kded6 ya está corriendo, se le descarga el módulo (--auto-start=no: no lo arranca si no está)
        Quickshell.execDetached(["busctl", "--user", "--auto-start=no", "call", "org.kde.kded6", "/kded", "org.kde.kded6", "unloadModule", "s", "devicenotifications"]);
    }

    // "Razer\x20Kiyo\x20Pro" → "Razer Kiyo Pro"
    function decode(text) { return (text || "").replace(/\\x([0-9a-f]{2})/gi, (_, h) => String.fromCharCode(parseInt(h, 16))).trim(); }

    function parse(block) {
        const e = {};
        for (const line of block.split("\n")) {
            const at = line.indexOf("=");
            if (at > 0) e[line.slice(0, at)] = line.slice(at + 1);
        }
        return e;
    }

    function handle(e) {
        const added = e.ACTION === "add";
        if (!added && e.ACTION !== "remove" || e.DEVTYPE !== "usb_device") return;
        if (/:09/.test(e.ID_USB_INTERFACES || "")) return;   // hubs (también los internos de monitores y teclados)
        // Algunos (celulares) se reconectan solos al cambiar de modo: un aviso por dispositivo cada 10 s
        const now = Date.now();
        const key = e.ACTION + e.PRODUCT;
        if (now - (lastShown[key] ?? 0) < 10000) return;
        lastShown[key] = now;
        const model = decode(e.ID_MODEL_ENC) || e.ID_MODEL_FROM_DATABASE || "USB device";
        const vendor = decode(e.ID_VENDOR_ENC).split(/[ ,]/)[0];
        const name = vendor && !model.toLowerCase().includes(vendor.toLowerCase()) ? `${vendor} ${model}` : model;
        // El sonido lo pone Notifs según Settings (System sounds → Device, la app USB y No molestar)
        Quickshell.execDetached(["notify-send", "-a", "USB", "-i", "drive-removable-media-usb", "-h", `string:x-shell-event:${added ? "device" : "device-off"}`,
            added ? "USB device connected" : "USB device disconnected", name]);
    }

    Process {
        id: monitor
        running: true
        command: ["udevadm", "monitor", "--udev", "--property", "--subsystem-match=usb/usb_device"]
        stdout: SplitParser { splitMarker: "\n\n"; onRead: block => root.handle(root.parse(block)) }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 3000; onTriggered: monitor.running = true }
}
