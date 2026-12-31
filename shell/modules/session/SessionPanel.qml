pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets
import qs.modules.sidebar

// Session panel (Ctrl+Alt+Del or the power button of the controls): one row per action. Arrows/Tab to move, Enter or its letter
// to pick. Restart / Shut down with pending updates asks first: update and then power off (setup update system --then,
// progress shown right here) or just do it.
Item {
    id: root
    implicitHeight: pending < 0 ? menu.implicitHeight : question.implicitHeight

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

    function init() { current = 0; pending = -1; followingRun = false; checkState = ""; passField.text = ""; forceActiveFocus(); }
    Component.onCompleted: init()
    Connections {      // asked again before it finished leaving
        target: GlobalState
        function onPanelChanged() { if (GlobalState.panel === "session") root.init(); }
    }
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
            root.forceActiveFocus();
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
        if (!Updates.busy) passField.input.forceActiveFocus(); else root.forceActiveFocus();
    }
    function checkDone() {
        // Closed meanwhile: the answer must not power anything off
        if (GlobalState.panel !== "session" || pending < 0 || checkState !== "checking") return;
        if (Updates.error) checkState = "failed";
        else if (Updates.count > 0 || Updates.busy) ask();
        else run(pending);
    }
    function run(i) {
        GlobalState.panel = "";
        actions[i].run();
    }
    function back() { pending = -1; followingRun = false; checkState = ""; forceActiveFocus(); }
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
        function onLaunched() { if (root.pending < 0) return; root.followingRun = true; root.forceActiveFocus(); }
        function onChecked() { root.checkDone(); }
        // Finished without powering off (cancelled, or it doesn't apply): back to the buttons, unless it failed
        // Checked once bindings settle, so a passing blink can't drop the countdown
        function onBusyChanged() { if (!Updates.busy) Qt.callLater(root.runEnded); }
    }

    Keys.onPressed: e => {
        if (e.key === Qt.Key_Escape || pending >= 0) return;      // Esc closes the panel (Sidebar.qml)
        const n = actions.length;
        if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) current = (current + 1) % n;
        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) current = (current - 1 + n) % n;
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) choose(current);
        else {
            const i = actions.findIndex(a => a.key === e.text.toUpperCase());
            if (i < 0) return;
            choose(i);
        }
        e.accepted = true;
    }

    Column {
        id: menu
        visible: root.pending < 0
        width: parent.width
        spacing: Theme.s(2)
        ProfileRow { width: parent.width }
        Item { width: 1; height: Theme.s(6) }
        Repeater {
            model: root.actions
            delegate: Column {
                id: entry
                required property var modelData
                required property int index
                width: menu.width
                // What turns the PC off, apart from what doesn't
                Item {
                    visible: entry.index === 3
                    width: parent.width; height: Theme.s(13)
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; x: Theme.s(10); width: parent.width - x * 2; height: 1; color: Theme.line }
                }
                MenuItem {
                    width: parent.width; height: Theme.s(42)
                    icon: entry.modelData.icon; text: entry.modelData.label; shortcut: entry.modelData.key
                    selected: root.current === entry.index
                    onHoveredChanged: if (hovered) root.current = entry.index
                    onTriggered: root.choose(entry.index)
                }
            }
        }
    }

    // Pending updates: update first, or power off right away
    Column {
        id: question
        visible: root.pending >= 0
        width: parent.width
        spacing: Theme.s(12)

        Item {
            width: parent.width; height: Theme.s(32)
            BarButton { id: backBtn; implicitWidth: Theme.s(32); implicitHeight: Theme.s(32); tooltip: "Back"; onClicked: root.back()
                Icon { text: "arrow_back"; size: Theme.s(19) } }
            Label {
                anchors { left: backBtn.right; leftMargin: Theme.s(8); right: parent.right; verticalCenter: parent.verticalCenter }
                text: root.showForm && !root.updateFailed ? `${Updates.count} update${Updates.count === 1 ? "" : "s"} waiting` : root.pendingAction?.label ?? ""
                color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold
            }
        }
        // Checking for updates before powering off (the count may be stale)
        Row {
            visible: root.checkState === "checking"
            spacing: Theme.s(12)
            Spinner { running: parent.visible; size: Theme.s(22); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.s(2)
                Label { text: "Checking for updates…"; color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.Medium }
                Label { text: `If there are none, it will ${root.verb} right away.`; color: Theme.textDim }
            }
        }
        Label {
            visible: root.checkState === "failed"
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            color: Theme.error
            text: `Couldn't check for updates (${Updates.error}). You can ${root.verb} anyway or go back.`
        }

        // Steps, bar, last log line and the countdown with "Don't restart"
        UpdateProgress {}
        Label {
            visible: Updates.busy && !root.updateThenPower
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            color: Theme.textHi
            text: `Wait for it to finish before you ${root.verb}: cutting it halfway can leave the system unable to boot.`
        }

        Label {
            visible: root.showForm
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            color: Theme.textDim
            text: `${Updates.repoPackages.length} from the repos, ${Updates.aurPackages.length} from the AUR. `
                  + `If the update fails, nothing is turned off.`
        }
        Label {
            visible: root.updateFailed
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            color: Theme.error
            text: `The update failed, nothing was turned off: ${Updates.lastRun?.message ?? ""}`
        }
        Label {
            visible: root.showForm && Updates.news.length > 0
            width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
            color: Theme.error
            text: "Arch news newer than your packages: " + Updates.news.join(" · ")
        }

        // sudo password: checked before launching, the field clears as soon as it's sent
        TextBox {
            id: passField
            visible: root.showForm
            width: parent.width; height: Theme.s(38)
            placeholder: "Password for sudo"
            input.echoMode: TextInput.Password
            enabled: Updates.authState !== "checking"
            error: Updates.authState === "wrong" || Updates.authState === "failed"
            onAccepted: root.submitPassword()
        }
        Label {
            visible: root.showForm && (Updates.authState === "wrong" || Updates.authState === "failed")
            text: Updates.authState === "wrong" ? "Wrong password" : "Couldn't check the password"
            color: Theme.error
        }

        component Choice: BarButton {
            property string text
            property bool primary: false
            width: question.width; implicitHeight: Theme.s(38)
            baseColor: primary ? Theme.primary : Theme.layer3
            Label { text: parent.parent.text; color: parent.parent.primary ? Theme.textOnPrimary : Theme.textHi; font.weight: Font.Medium }
        }
        Column {
            width: parent.width
            spacing: Theme.s(8)
            Choice { visible: root.showForm; primary: true; enabled: Updates.authState !== "checking"
                text: Updates.authState === "checking" ? "Checking…" : `Update and ${root.verb}`; onClicked: root.submitPassword() }
            Choice { visible: !root.updateThenPower
                text: Updates.busy ? `${root.pendingAction?.label ?? ""} anyway` : `Just ${root.verb}`; onClicked: root.run(root.pending) }
            Choice { visible: root.updateFailed && !!Updates.lastRun?.log
                text: "Open log"; onClicked: { GlobalState.panel = ""; Updates.openLog(); } }
        }
    }
}
