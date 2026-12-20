pragma Singleton
import QtQuick
import Quickshell

// Pomodoro y cronómetro del sidebar. Siguen corriendo con el sidebar cerrado; el pomodoro avisa con
// una notificación al terminar cada fase.
Singleton {
    id: root

    // ---------- pomodoro ----------
    property int focusMinutes: 25
    property int breakMinutes: 5
    property int longBreakMinutes: 15
    property bool pomoRunning: false
    property string phase: "focus"          // focus | break | longBreak
    property int cycle: 0                   // focos completados
    property real pomoEnd: 0                // epoch ms en que termina la fase (si corre)
    property int pomoLeft: focusMinutes * 60 // segundos restantes (si está en pausa)
    readonly property int phaseLength: (phase === "focus" ? focusMinutes : phase === "break" ? breakMinutes : longBreakMinutes) * 60
    property real now: Date.now()

    readonly property int pomoRemaining: pomoRunning ? Math.max(0, Math.ceil((pomoEnd - now) / 1000)) : pomoLeft
    readonly property real pomoProgress: 1 - pomoRemaining / Math.max(1, phaseLength)

    function pomoToggle() {
        if (pomoRunning) { pomoLeft = pomoRemaining; pomoRunning = false; }
        else { pomoEnd = Date.now() + pomoLeft * 1000; pomoRunning = true; }
    }
    function pomoReset() { pomoRunning = false; phase = "focus"; cycle = 0; pomoLeft = focusMinutes * 60; }
    function pomoSkip() { nextPhase(false); }
    function nextPhase(notify) {
        if (phase === "focus") { cycle++; phase = cycle % 4 === 0 ? "longBreak" : "break"; }
        else phase = "focus";
        pomoLeft = phaseLength;
        if (pomoRunning) pomoEnd = Date.now() + pomoLeft * 1000;
        // Categoría de alarma: suena con "Timer and alarm" y pasa No molestar (Settings → Notifications)
        if (notify) Quickshell.execDetached(["notify-send", "-a", "Pomodoro", "-i", "alarm-symbolic", "-c", "x-alarm",
            phase === "focus" ? "Back to focus" : "Time for a break",
            phase === "focus" ? `${focusMinutes} minutes` : `${phase === "break" ? breakMinutes : longBreakMinutes} minutes`]);
    }

    // ---------- cronómetro ----------
    property bool swRunning: false
    property real swStart: 0
    property real swAccum: 0
    property var laps: []
    readonly property real swElapsed: swAccum + (swRunning ? now - swStart : 0)
    function swToggle() {
        if (swRunning) { swAccum += Date.now() - swStart; swRunning = false; }
        else { swStart = Date.now(); swRunning = true; }
    }
    function swLap() { if (swRunning) laps = [swElapsed, ...laps]; }
    function swReset() { swRunning = false; swAccum = 0; laps = []; }

    Timer {
        running: root.pomoRunning || root.swRunning
        interval: root.swRunning ? 47 : 250
        repeat: true
        onTriggered: {
            root.now = Date.now();
            if (root.pomoRunning && root.pomoRemaining <= 0) root.nextPhase(true);
        }
    }
}
