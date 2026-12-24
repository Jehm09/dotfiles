pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Headphones at power-on connect as soon as Bluetooth is ready, but that's before login, when the user's
// audio doesn't exist yet; BlueZ can't open their audio and they disconnect for good.
// At shell startup (session already up) trusted audio devices that aren't connected get a connect call.
// If they're off or far away, the attempt just fails.
Singleton {
    id: root
    property int tries: 0

    function start(): void { tries = 0; wait.restart(); }

    Timer {
        id: wait
        interval: 4000    // let WirePlumber finish registering Bluetooth audio
        onTriggered: {
            // The adapter can take longer than the login: retry for a while
            if (!(Bluetooth.defaultAdapter?.enabled ?? false)) {
                if (++root.tries < 8) restart();
                return;
            }
            Bluetooth.devices.values
                .filter(d => d.paired && d.trusted && !d.connected && (d.icon ?? "").startsWith("audio-"))
                .forEach(d => d.connect());
        }
    }
}
