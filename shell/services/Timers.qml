pragma Singleton
import QtQuick
import Quickshell

// Sidebar pomodoro and stopwatch. They keep running with the sidebar closed; the pomodoro sends a
// notification when each phase ends. State survives shell reloads (any change to its files reloads it,
// and they used to go back to a paused 25:00).
Singleton {
    id: root

    PersistentProperties {
        id: saved
        reloadableId: "timers"
        property bool pomoRunning: false
        property string phase: "focus"
        property int cycle: 0
        property real pomoEnd: 0
        property int pomoLeft: 25 * 60
        property bool swRunning: false
        property real swStart: 0
        property real swAccum: 0
        property var laps: []
    }

    // ---------- pomodoro ----------
    property int focusMinutes: 25
    property int breakMinutes: 5
    property int longBreakMinutes: 15
    property alias pomoRunning: saved.pomoRunning
    property alias phase: saved.phase       // focus | break | longBreak
    property alias cycle: saved.cycle       // focos completados
    property alias pomoEnd: saved.pomoEnd   // epoch ms when the phase ends (if running)
    property alias pomoLeft: saved.pomoLeft // seconds left (if paused)
    readonly property int phaseLength: (phase === "focus" ? focusMinutes : phase === "break" ? breakMinutes : longBreakMinutes) * 60
    property real now: Date.now()

    readonly property int pomoRemaining: pomoRunning ? Math.max(0, Math.ceil((pomoEnd - now) / 1000)) : pomoLeft
    readonly property real pomoProgress: 1 - pomoRemaining / Math.max(1, phaseLength)

    function pomoToggle() {
        if (pomoRunning) { pomoLeft = pomoRemaining; pomoRunning = false; }
        else { now = Date.now(); pomoEnd = now + pomoLeft * 1000; pomoRunning = true; }
    }
    function pomoReset() { pomoRunning = false; phase = "focus"; cycle = 0; pomoLeft = focusMinutes * 60; }
    function pomoSkip() { nextPhase(false); }
    function nextPhase(notify) {
        if (phase === "focus") { cycle++; phase = cycle % 4 === 0 ? "longBreak" : "break"; }
        else phase = "focus";
        pomoLeft = phaseLength;
        if (pomoRunning) pomoEnd = Date.now() + pomoLeft * 1000;
        // Alarm category: plays with "Timer and alarm" and gets past Do not disturb (Settings → Notifications)
        if (notify) Quickshell.execDetached(["notify-send", "-a", "Pomodoro", "-i", "alarm-symbolic", "-c", "x-alarm",
            phase === "focus" ? "Back to focus" : "Time for a break",
            phase === "focus" ? `${focusMinutes} minutes` : `${phase === "break" ? breakMinutes : longBreakMinutes} minutes`]);
    }

    // ---------- stopwatch ----------
    property alias swRunning: saved.swRunning
    property alias swStart: saved.swStart
    property alias swAccum: saved.swAccum
    property alias laps: saved.laps
    readonly property real swElapsed: swAccum + (swRunning ? now - swStart : 0)
    function swToggle() {
        if (swRunning) { swAccum += Date.now() - swStart; swRunning = false; }
        else { now = Date.now(); swStart = now; swRunning = true; }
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
