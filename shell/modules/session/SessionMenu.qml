pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Session menu (Ctrl+Alt+Del or the sidebar power button). Arrows/Tab to move,
// Enter to pick, Esc or a click outside to close. Restart / Shut down with pending updates asks first:
// update and then power off (setup update system --then, progress shown right here) or just do it.
Scope {
    FocusedScreen { id: fs; shown: GlobalState.sessionOpen }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            // Open and already created (so entrance animations run on creation)
            property bool ready: false
            readonly property bool open: GlobalState.sessionOpen && ready
            Component.onCompleted: { ready = true; init(); }
            screen: fs.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:session"
            WlrLayershell.keyboardFocus: GlobalState.sessionOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"

            readonly property var actions: [
                { icon: "lock", label: "Lock", key: "L", run: () => Session.lock() },
                { icon: "dark_mode", label: "Sleep", key: "S", run: () => Session.suspend() },
                { icon: "logout", label: "Log out", key: "O", run: () => Session.logout() },
                { icon: "restart_alt", label: "Restart", key: "R", then: "reboot", run: () => Session.reboot() },
                { icon: "power_settings_new", label: "Shut down", key: "P", then: "poweroff", run: () => Session.poweroff() },
                { icon: "developer_board", label: "Firmware", key: "F", run: () => Session.rebootToFirmware() }
            ]
            property int current: 0
            // Restart / Shut down waiting for the update question (index in actions, -1 = none)
            property int pending: -1
            readonly property var pendingAction: pending >= 0 ? actions[pending] : null
            readonly property string verb: pendingAction?.then === "reboot" ? "restart" : "shut down"

            Connections {
                target: GlobalState
                function onSessionOpenChanged() { if (GlobalState.sessionOpen) win.init(); }
            }

            function init() { current = 0; pending = -1; followingRun = false; checkState = ""; grid.forceActiveFocus(); }
            // Always checks before powering off: the count can be stale (30 min timer, or packages changed by hand with
            // pacman since the last check). "" | "checking" | "failed"
            property string checkState: ""
            readonly property bool showForm: !Updates.busy && checkState === ""
            // The panel is showing a run (launched here, or reopened while one runs or counts down): when it ends without
            // powering off it goes back to the buttons; if it failed, the panel says so instead
            property bool followingRun: false
            readonly property bool updateFailed: followingRun && !Updates.busy && Updates.lastRun?.state === "error"

            function choose(i) {
                if (!actions[i].then || !Updates.setupPath) { run(i); return; }
                pending = i;
                if (!Updates.busy) {
                    checkState = "checking";
                    confirmPanel.forceActiveFocus();
                    Updates.refresh();
                    return;
                }
                ask();
            }
            // The form (or the progress, if an update is already running)
            function ask() {
                checkState = "";
                Updates.resetAuth();
                passField.text = "";
                followingRun = Updates.busy;
                if (!Updates.busy) passField.input.forceActiveFocus(); else confirmPanel.forceActiveFocus();
            }
            function checkDone() {
                if (pending < 0 || checkState !== "checking") return;
                if (Updates.error) checkState = "failed";
                else if (Updates.count > 0 || Updates.busy) ask();
                else run(pending);
            }
            function run(i) {
                GlobalState.sessionOpen = false;
                actions[i].run();
            }
            function back() { pending = -1; followingRun = false; checkState = ""; grid.forceActiveFocus(); }
            function runEnded() { if (!Updates.busy && followingRun && !updateFailed) back(); }
            function submitPassword() {
                if (Updates.authState === "checking" || passField.text.length === 0) return;
                const pw = passField.text;
                passField.text = "";
                Updates.startUpdate(pendingAction.then, pw);
            }
            // The running update powers off by itself when done (launched from here or Settings with --then)
            readonly property bool updateThenPower: Updates.busy && !!(Updates.lastRun?.state === "running" || Updates.powerPending
                ? Updates.lastRun?.then : Updates.pendingThen)
            // Launched: the panel turns into the progress; the password field is gone, Esc goes to the panel
            Connections {
                target: Updates
                function onLaunched() { if (win.pending < 0) return; win.followingRun = true; confirmPanel.forceActiveFocus(); }
                function onChecked() { win.checkDone(); }
                // Finished without powering off (cancelled, or it doesn't apply): back to the buttons, unless it failed
                // Checked once bindings settle, so a passing blink can't drop the countdown
                function onBusyChanged() { if (!Updates.busy) Qt.callLater(win.runEnded); }
            }

            Rectangle {
                id: veil
                anchors.fill: parent
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.82)
                opacity: win.open ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.ms(220) } }
                MouseArea { anchors.fill: parent; onClicked: GlobalState.sessionOpen = false }
            }

            Column {
                anchors.centerIn: parent
                spacing: Theme.s(22)
                opacity: veil.opacity
                scale: Theme.reduceMotion ? 1 : 0.95 + 0.05 * veil.opacity

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.s(4)
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Session"; color: Theme.textHi; font.pixelSize: Theme.s(24); font.weight: Font.Medium }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Uptime.text; color: Theme.text }
                }

                Row {
                    id: grid
                    visible: win.pending < 0
                    spacing: Theme.s(12)
                    focus: true
                    Keys.onPressed: e => {
                        const n = win.actions.length;
                        if (e.key === Qt.Key_Escape) GlobalState.sessionOpen = false;
                        else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) win.current = (win.current + 1) % n;
                        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) win.current = (win.current - 1 + n) % n;
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) win.choose(win.current);
                        else {
                            const i = win.actions.findIndex(a => a.key === e.text.toUpperCase());
                            if (i < 0) return;
                            win.choose(i);
                        }
                        e.accepted = true;
                    }

                    Repeater {
                        model: win.actions
                        delegate: Rectangle {
                            id: btn
                            required property var modelData
                            required property int index
                            readonly property bool selected: win.current === index
                            width: Theme.s(118); height: Theme.s(118)
                            radius: Theme.radiusCard
                            color: selected ? Theme.primaryContainer : Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.9)
                            border.width: 1
                            border.color: selected ? Theme.primary : Theme.line
                            scale: area.pressed ? 0.96 : 1
                            Behavior on color { ColorAnim { duration: 140 } }
                            Behavior on scale { Anim { duration: Theme.ms(150) } }
                            Column {
                                anchors.centerIn: parent
                                spacing: Theme.s(10)
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; text: btn.modelData.icon; size: Theme.s(34); fill: btn.selected
                                    color: btn.selected ? Theme.textOnPrimaryContainer : Theme.text }
                                Label { anchors.horizontalCenter: parent.horizontalCenter; text: btn.modelData.label
                                    color: btn.selected ? Theme.textOnPrimaryContainer : Theme.text }
                            }
                            Label {
                                anchors { top: parent.top; right: parent.right; margins: Theme.s(8) }
                                text: btn.modelData.key; color: Theme.textDim; font.pixelSize: Theme.s(11); font.family: Theme.fontMono
                            }
                            MouseArea {
                                id: area
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.current = btn.index
                                onClicked: win.choose(btn.index)
                            }
                        }
                    }
                }

                // Pending updates: update first, or power off right away
                Rectangle {
                    id: confirmPanel
                    visible: win.pending >= 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Theme.s(560)
                    height: confirmColumn.implicitHeight + Theme.s(40)
                    radius: Theme.radiusCard
                    // While updating, the progress card is the panel
                    color: Updates.busy ? "transparent" : Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.95)
                    border.width: Updates.busy ? 0 : 1; border.color: Theme.line
                    Keys.onEscapePressed: win.back()

                    Column {
                        id: confirmColumn
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Updates.busy ? 0 : Theme.s(20) }
                        spacing: Theme.s(12)

                        // Checking for updates before powering off (the count may be stale)
                        Row {
                            visible: win.checkState === "checking"
                            spacing: Theme.s(12)
                            Spinner { running: parent.visible; size: Theme.s(22); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.s(2)
                                Label { text: "Checking for updates…"; color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.Medium }
                                Label { text: `If there are none, it will ${win.verb} right away.`; color: Theme.textDim }
                            }
                        }
                        Label {
                            visible: win.checkState === "failed"
                            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
                            color: Theme.error
                            text: `Couldn't check for updates (${Updates.error}). You can ${win.verb} anyway or go back.`
                        }

                        // Steps, bar, last log line and the countdown with "Don't restart"
                        UpdateProgress {}
                        Label {
                            visible: Updates.busy && !win.updateThenPower
                            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
                            color: Theme.textHi
                            text: `Wait for it to finish before you ${win.verb}: cutting it halfway can leave the system unable to boot.`
                        }

                        Row {
                            visible: win.showForm
                            spacing: Theme.s(10)
                            Icon { text: "deployed_code"; size: Theme.s(22); color: Theme.tertiary; anchors.verticalCenter: parent.verticalCenter }
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: `${Updates.count} update${Updates.count === 1 ? "" : "s"} waiting`
                                color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.Medium
                            }
                        }
                        Label {
                            visible: win.showForm
                            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
                            color: Theme.textDim
                            text: `${Updates.repoPackages.length} from the repos, ${Updates.aurPackages.length} from the AUR. `
                                  + `If the update fails, nothing is turned off. Esc to go back.`
                        }
                        Label {
                            visible: win.updateFailed
                            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
                            color: Theme.error
                            text: `The update failed, nothing was turned off: ${Updates.lastRun?.message ?? ""}`
                        }
                        Label {
                            visible: win.showForm && Updates.news.length > 0
                            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
                            color: Theme.error
                            text: "Arch news newer than your packages: " + Updates.news.join(" · ")
                        }

                        // sudo password: checked before launching, the field clears as soon as it's sent
                        TextBox {
                            id: passField
                            visible: win.showForm
                            width: parent.width
                            placeholder: "Password for sudo"
                            input.echoMode: TextInput.Password
                            enabled: Updates.authState !== "checking"
                            error: Updates.authState === "wrong" || Updates.authState === "failed"
                            onAccepted: win.submitPassword()
                            input.Keys.onEscapePressed: win.back()
                        }
                        Label {
                            visible: win.showForm && (Updates.authState === "wrong" || Updates.authState === "failed")
                            text: Updates.authState === "wrong" ? "Wrong password" : "Couldn't check the password"
                            color: Theme.error
                        }

                        Row {
                            anchors.right: parent.right
                            spacing: Theme.s(8)
                            BarButton {
                                visible: win.updateFailed && !!Updates.lastRun?.log
                                implicitHeight: Theme.s(36); padding: Theme.s(14); baseColor: Theme.layer3
                                onClicked: { GlobalState.sessionOpen = false; Updates.openLog(); }
                                Label { text: "Open log" }
                            }
                            // While updating, closing the menu doesn't stop anything
                            BarButton {
                                implicitHeight: Theme.s(36); padding: Theme.s(14); baseColor: Theme.layer3
                                onClicked: Updates.busy ? GlobalState.sessionOpen = false : win.back()
                                Label { text: Updates.busy ? "Hide" : "Back" }
                            }
                            BarButton {
                                visible: !win.updateThenPower
                                implicitHeight: Theme.s(36); padding: Theme.s(14); baseColor: Theme.layer3
                                onClicked: win.run(win.pending)
                                Label { text: Updates.busy ? `${win.pendingAction?.label ?? ""} anyway` : `Just ${win.verb}` }
                            }
                            BarButton {
                                visible: win.showForm
                                implicitHeight: Theme.s(36); padding: Theme.s(14); baseColor: Theme.primary
                                enabled: Updates.authState !== "checking"
                                onClicked: win.submitPassword()
                                Label {
                                    text: Updates.authState === "checking" ? "Checking…" : `Update and ${win.verb}`
                                    color: Theme.textOnPrimary
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
