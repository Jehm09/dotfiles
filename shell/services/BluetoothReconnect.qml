pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Audífonos al encender el PC: se conectan solos apenas el Bluetooth está listo, pero eso es antes del login, cuando
// todavía no existe el audio del usuario; BlueZ no puede abrirles el sonido y se desconectan para no volver.
// Al arrancar el shell (ya con sesión) se llama a los de audio de confianza que no estén conectados. Si están
// apagados o lejos, el intento falla sin más.
Singleton {
    id: root
    property int tries: 0

    function start(): void { tries = 0; wait.restart(); }

    Timer {
        id: wait
        interval: 4000    // que WirePlumber termine de registrar el audio Bluetooth
        onTriggered: {
            // El adaptador puede tardar más que el login: se reintenta un rato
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
