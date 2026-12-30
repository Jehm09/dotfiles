pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pam
import qs.common
import qs.services

// Lock screen (ext-session-lock). Activated by hypridle/loginctl lock-session with the global
// "lock" shortcut (Super+L), or `qs -p <shell> ipc call lock activate`.
// The state (text, error, fingerprint) is a single one shared by the surfaces on every monitor.
Scope {
    id: root
    property bool locked: false
    readonly property string user: Quickshell.env("USER") ?? ""
    property string text: ""
    property bool busy: false
    property bool failed: false
    property int failCount: 0
    property bool fingerprintReady: false
    signal refocus()

    function lock() {
        // Locking again while it was leaving: cancel the exit
        if (leaving) { leaveTimer.stop(); leaving = false; }
        if (locked) return;
        reset();
        locked = true;
        startFinger();
    }
    function reset() { text = ""; busy = false; failed = false; }

    function tryUnlock() {
        if (busy || text.length === 0) return;
        busy = true;
        pam.start();
    }
    function unlocked() {
        if (leaving) return;
        if (!preview && Config.options.lock.unlockKeyring && text.length > 0)
            keyring.exec({ environment: ({ "UNLOCK_PASSWORD": text }), command: [Paths.scripts + "/keyring/unlock.sh"] });
        stopFinger();
        leaving = true;
        leaveTimer.restart();
    }
    // Animated exit: LockSurface undoes the entrance (blur, clock back in place) and only then unlocks
    property bool leaving: false
    Timer {
        id: leaveTimer
        interval: Theme.reduceMotion ? 0 : 450
        onTriggered: {
            if (root.preview) GlobalState.lockPreview = false;
            else root.locked = false;
            root.leaving = false;
            root.reset();
        }
    }

    // Clears what was typed if left halfway
    Timer { interval: 15000; running: root.text.length > 0 && !root.busy; onTriggered: root.text = "" }
    onTextChanged: if (text.length > 0) failed = false

    PamContext {
        id: pam
        onPamMessage: { if (responseRequired) respond(root.text); }
        onCompleted: result => {
            if (result === PamResult.Success) { root.unlocked(); return; }
            root.busy = false;
            root.text = "";
            root.failed = true;
            root.failCount++;
        }
    }

    // Fingerprint in parallel: retries by itself if fprintd times out
    PamContext {
        id: fingerPam
        configDirectory: "pam"
        config: "fprintd.conf"
        onCompleted: result => {
            if (result === PamResult.Success) root.unlocked();
            else if (result === PamResult.Error && root.locked) retryFinger.start();
        }
    }
    Timer { id: retryFinger; interval: 500; onTriggered: root.startFinger() }
    function startFinger() {
        if (root.fingerprintReady && Config.options.lock.fingerprint && !fingerPam.active) fingerPam.start();
    }
    function stopFinger() { if (fingerPam.active) fingerPam.abort(); }

    Process {
        running: true
        command: ["bash", "-c", "fprintd-list \"$USER\" 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: root.fingerprintReady = text.includes("Fingerprints for user") }
    }
    Process { id: keyring }

    WlSessionLock {
        id: sessionLock
        locked: root.locked
        WlSessionLockSurface {
            id: surface
            color: Theme.bg
            LockSurface {
                anchors.fill: parent
                lock: root
                screen: surface.screen
            }
        }
    }

    // Preview without locking the session (to try changes safely): Esc closes it
    readonly property bool preview: GlobalState.lockPreview
    onPreviewChanged: if (preview) reset()
    FocusedScreen { id: previewFs; shown: root.preview; closeDelay: 0 }
    LazyLoader {
        active: previewFs.alive
        PanelWindow {
            id: previewWin
            screen: previewFs.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:lockpreview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: Theme.bg
            LockSurface {
                anchors.fill: parent
                lock: root
                screen: previewWin.screen
                focus: true
                Keys.onEscapePressed: GlobalState.lockPreview = false
            }
        }
    }

    IpcHandler {
        target: "lock"
        function activate(): void { root.lock(); }
        function preview(): void { root.reset(); GlobalState.lockPreview = true; }
        function endPreview(): void { GlobalState.lockPreview = false; }
        function focus(): void { root.refocus(); }
    }
    GlobalShortcut { name: "lock"; description: "Lock the screen"; onPressed: root.lock() }
    // Super+Ctrl+L: also the RGB off until unlocking (the keybind turns off the screens)
    GlobalShortcut { name: "lockDark"; description: "Lock with the lights off"; onPressed: { root.lock(); Lighting.dark = true; } }
    onLockedChanged: if (!locked) Lighting.dark = false
    Connections { target: GlobalState; function onLockRequested() { root.lock(); } }
    // Back from suspend (hypridle): give focus back to the password field
    GlobalShortcut { name: "lockFocus"; description: "Refocus the lock screen"; onPressed: root.refocus() }
}
