import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Actualizaciones: los paquetes del sistema (mismo backend y pasos que el Settings de end-4: contraseña,
// noticias de Arch, pacdiff, Secure Boot) y el shell (git pull del repo dotfiles).
Page {
    id: page
    title: "Update"
    description: "System packages and this shell."

    Section {
        icon: "deployed_code"; title: "System packages"
        subtitle: "Repos and AUR with `setup update system`, in the background: closing this window doesn't stop it"

        Notice { visible: Updates.error !== ""; icon: "error"; tone: Theme.error; text: Updates.error }
        UpdateProgress {}
        Notice { visible: Updates.rebootReasons.length > 0; icon: "restart_alt"
            text: "Reboot to finish the last update:\n" + Updates.rebootReasons.join("\n") }
        Notice { visible: Updates.unsignedBootFiles.length > 0; icon: "gpp_bad"; tone: Theme.error
            text: "Secure Boot: these boot files aren't signed and Linux won't boot until they are. Run `sudo sbctl sign -s <file>` and `sudo sbctl verify` before rebooting:\n"
                + Updates.unsignedBootFiles.join("\n") }
        Notice { visible: Updates.news.length > 0; icon: "newspaper"; action: "Read"; onActed: Qt.openUrlExternally("https://archlinux.org/news/")
            text: "Arch news newer than your packages; some ask for manual steps before updating:\n" + Updates.news.join("\n") }
        Notice { visible: Updates.packageManagerRunning && !Updates.running; icon: "lock"
            text: "pacman is running (or left /var/lib/pacman/db.lck behind): Update waits until it finishes." }

        SettingRow { divider: false; icon: "deployed_code"; label: "Official repositories"
            description: { const r = Updates.status?.repo; return !r ? "…" : !r.checked ? r.error : r.packages.length > 0 ? `${r.packages.length} updates` : "Up to date"; } }
        SettingRow { icon: "package_2"; label: Updates.status?.helper ? `AUR (${Updates.status.helper})` : "AUR"
            description: { const r = Updates.status?.aur; return !r ? "…" : !r.checked ? r.error : r.packages.length > 0 ? `${r.packages.length} updates` : "Up to date"; } }
        SettingRow { icon: "difference"; label: ".pacnew"
            description: Updates.pacnew.length > 0 ? `${Updates.pacnew.length} config files to merge:\n` + Updates.pacnew.join("\n") : "None"
            BarButton { visible: Updates.pacnew.length > 0; implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                tooltip: "Opens `sudo pacdiff` in a terminal"; onClicked: Updates.mergePacnew(); Label { text: "Merge" } } }
        SettingRow { visible: Updates.ignored.length > 0; icon: "block"; label: "Ignored"
            description: Updates.ignored.join(", ") + " (IgnorePkg in /etc/pacman.conf)" }
        SettingRow { icon: "update"; label: "Checked"
            description: Updates.status?.checkedAt ? new Date(Updates.status.checkedAt).toLocaleString(Qt.locale(), Locale.ShortFormat) : "…" }

        // Lista de paquetes
        Column {
            visible: page.showPackages && Updates.count > 0
            width: parent.width
            topPadding: Theme.s(6)
            Repeater {
                model: [...Updates.repoPackages.map(p => `${p.name}  ${p.from} → ${p.to}`), ...Updates.aurPackages.map(p => `${p.name}  ${p.from} → ${p.to}  (AUR)`)]
                delegate: Label {
                    required property string modelData
                    width: parent.width; leftPadding: Theme.s(32)
                    text: modelData; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); color: Theme.textDim
                }
            }
        }

        // Botones
        Flow {
            width: parent.width
            topPadding: Theme.s(10)
            spacing: Theme.s(8)
            BarButton {
                implicitHeight: Theme.s(32); padding: Theme.s(12); baseColor: Theme.layer2
                enabled: Updates.setupPath !== "" && !Updates.checking
                onClicked: Updates.refresh()
                Icon { text: "refresh"; size: Theme.s(17); anchors.verticalCenter: parent.verticalCenter
                    RotationAnimation on rotation { running: Updates.checking; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
                Label { text: Updates.checking ? "Checking…" : "Check"; anchors.verticalCenter: parent.verticalCenter }
            }
            BarButton {
                id: updateBtn
                readonly property bool can: Updates.setupPath !== "" && !Updates.busy && !Updates.packageManagerRunning && !Updates.upToDate && !Updates.checking
                implicitHeight: Theme.s(32); padding: Theme.s(12)
                baseColor: can && Updates.count > 0 ? Theme.primary : Theme.layer2
                enabled: can
                tooltip: Updates.upToDate ? "Nothing to update" : "Runs the update here, without questions"
                onClicked: { Updates.resetAuth(); page.askingPassword = true; passField.input.forceActiveFocus(); }
                Icon { text: "system_update_alt"; size: Theme.s(17); anchors.verticalCenter: parent.verticalCenter
                    color: updateBtn.can && Updates.count > 0 ? Theme.onPrimary : Theme.text }
                Label { anchors.verticalCenter: parent.verticalCenter
                    text: Updates.busy ? "Running…" : Updates.upToDate ? "Up to date" : "Update"
                    color: updateBtn.can && Updates.count > 0 ? Theme.onPrimary : Theme.text }
            }
            BarButton {
                visible: Updates.count > 0
                implicitHeight: Theme.s(32); padding: Theme.s(12); baseColor: Theme.layer2
                onClicked: page.showPackages = !page.showPackages
                Icon { text: page.showPackages ? "expand_less" : "expand_more"; size: Theme.s(17); anchors.verticalCenter: parent.verticalCenter }
                Label { text: page.showPackages ? "Hide packages" : `Show ${Updates.count} packages`; anchors.verticalCenter: parent.verticalCenter }
            }
        }

        // Contraseña de sudo: se valida antes de lanzar y el campo se vacía apenas se envía
        Column {
            visible: page.askingPassword && !Updates.upToDate && !Updates.busy
            width: parent.width
            topPadding: Theme.s(10)
            spacing: Theme.s(6)
            Row {
                spacing: Theme.s(6)
                TextBox {
                    id: passField
                    width: Theme.s(320)
                    placeholder: "Password for sudo"
                    input.echoMode: TextInput.Password
                    enabled: Updates.authState !== "checking"
                    error: Updates.authState === "wrong" || Updates.authState === "failed"
                    onAccepted: page.submitPassword()
                    input.Keys.onEscapePressed: page.askingPassword = false
                }
                BarButton { implicitHeight: Theme.s(32); padding: Theme.s(12); baseColor: Theme.layer2
                    onClicked: page.askingPassword = false; Label { text: "Cancel" } }
                BarButton { implicitHeight: Theme.s(32); padding: Theme.s(12); baseColor: Theme.primary
                    enabled: Updates.authState !== "checking"; onClicked: page.submitPassword()
                    Label { text: Updates.authState === "checking" ? "Checking…" : "Update"; color: Theme.onPrimary } }
            }
            Label {
                visible: Updates.authState === "wrong" || Updates.authState === "failed"
                text: Updates.authState === "wrong" ? "Wrong password" : "Couldn't check the password"
                color: Theme.error
            }
        }

        Label {
            width: parent.width
            topPadding: Theme.s(10)
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            text: "It answers nothing: if something needs a decision (a file conflict, a package replacement) it stops and logs it instead of waiting. To answer by hand, run `setup update system` in a terminal."
            font.pixelSize: Theme.s(11.5); color: Theme.textDim
        }
    }

    Section {
        id: lastRun
        icon: "history"; title: "Last system update"
        readonly property var run: Updates.lastRun
        SettingRow {
            divider: false
            visible: !lastRun.run
            label: "No update has run from here yet"
        }
        SettingRow {
            divider: false
            visible: !!lastRun.run
            icon: { switch (lastRun.run?.state) { case "ok": return "check_circle"; case "warning": return "warning";
                case "running": return Updates.running ? "hourglass_top" : "cancel"; default: return "error"; } }
            label: { switch (lastRun.run?.state) { case "ok": return "Finished"; case "warning": return "With warnings";
                case "running": return Updates.running ? "Running" : "Interrupted"; default: return "Failed"; } }
            description: lastRun.run?.state === "running" ? (Updates.running ? `Step: ${lastRun.run.step}` : `Stopped during: ${lastRun.run.step}`) : (lastRun.run?.message ?? "")
            BarButton { visible: !!lastRun.run?.log; implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                onClicked: Updates.openLog(); Label { text: "Open log" } }
        }
        SettingRow {
            visible: !!lastRun.run
            icon: "schedule"; label: "When"
            description: { const r = lastRun.run, f = t => t ? new Date(t).toLocaleString(Qt.locale(), Locale.ShortFormat) : "";
                return r?.finished ? `${f(r.started)} → ${f(r.finished)}` : f(r?.started); }
        }
    }

    Section {
        icon: "terminal"; title: "Shell"
        SettingRow { divider: false; label: "Update the shell"; description: page.shellStatus
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: page.behind > 0 ? Theme.primary : Theme.layer2
                enabled: !page.busy && page.tracked
                Label { text: page.busy ? "Working…" : page.behind > 0 ? "Update" : "Check again"; color: page.behind > 0 ? Theme.onPrimary : Theme.text }
                onClicked: page.behind > 0 ? pull.running = true : check.running = true } }
        SettingRow {
            label: "New end-4 commits"
            description: {
                if (!Upstream.available) return "No end-4 clone in ~/.local/share/dotfiles/upstream";
                if (Upstream.checking) return "Checking…";
                if (!Upstream.checkedAt) return "A heads-up when end-4 changes something worth copying";
                const offline = Upstream.fetched ? "" : " (offline, last known)";
                return (Upstream.count === 0 ? "Nothing new since your copy" : `${Upstream.count} commits since your copy (${Upstream.base})`) + offline;
            }
            Row {
                spacing: Theme.s(8)
                BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2; anchors.verticalCenter: parent.verticalCenter
                    enabled: Upstream.available && !Upstream.checking; onClicked: Upstream.check()
                    Icon { text: "refresh"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter
                        RotationAnimation on rotation { running: Upstream.checking; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
                    Label { text: "Check"; anchors.verticalCenter: parent.verticalCenter } }
                BarButton { visible: Upstream.count > 0; implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                    anchors.verticalCenter: parent.verticalCenter; tooltip: "Compare on GitHub"
                    onClicked: Qt.openUrlExternally(Upstream.compareUrl)
                    Icon { text: "open_in_new"; size: Theme.s(16); anchors.verticalCenter: parent.verticalCenter } }
            }
        }
        // Los más nuevos primero; el resto se ve en GitHub
        Column {
            visible: Upstream.count > 0
            width: parent.width
            leftPadding: Theme.s(4)
            bottomPadding: Theme.s(6)
            spacing: Theme.s(3)
            Repeater {
                model: Upstream.commits.slice(0, 12)
                Row {
                    required property var modelData
                    spacing: Theme.s(10)
                    Label { width: Theme.s(56); text: modelData.hash; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); color: Theme.primary }
                    Label { width: Theme.s(64); text: new Date(modelData.time).toLocaleDateString(Qt.locale(), "d MMM"); font.pixelSize: Theme.s(11.5); color: Theme.textDim }
                    Label { width: page.width - Theme.s(200); text: modelData.subject; font.pixelSize: Theme.s(12); elide: Text.ElideRight }
                }
            }
            Label { visible: Upstream.count > 12; text: `…and ${Upstream.count - 12} more`; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
        }
        SettingRow { label: "Notify me"; description: "Checks every 6 hours and tells you once per new batch"
            Switch { checked: Config.options.updates.end4Notify; onToggled: Config.options.updates.end4Notify = !Config.options.updates.end4Notify } }
    }

    property bool showPackages: false
    property bool askingPassword: false
    function submitPassword() {
        if (Updates.authState === "checking" || passField.text.length === 0) return;
        const pw = passField.text;
        passField.text = "";
        Updates.startUpdate("", pw);
    }
    Connections { target: Updates; function onLaunched() { page.askingPassword = false; } }

    // ---- el shell vive en el repo dotfiles: estado frente a GitHub y `git pull` ----
    // Al guardar los archivos nuevos el shell se recarga solo; si cambió shellctl (Rust) se recompila.
    property bool tracked: true
    property int behind: 0
    property int localChanges: 0
    property string result: ""
    readonly property bool busy: check.running || pull.running
    readonly property string shellStatus: busy ? "Checking GitHub…"
        : !tracked ? "shell/ isn't committed to the dotfiles repo yet: commit and push it first"
        : result !== "" ? result
        : (behind > 0 ? `${behind} new commit${behind > 1 ? "s" : ""} on GitHub` : "Up to date with GitHub")
          + (localChanges > 0 ? ` · ${localChanges} local change${localChanges > 1 ? "s" : ""} in shell/` : "")
    Component.onCompleted: { check.running = true; if (!Upstream.checkedAt) Upstream.check(); }

    Process {
        id: check
        workingDirectory: Quickshell.shellPath("")
        command: ["bash", "-c", "git fetch --quiet 2>/dev/null; echo \"$(git ls-files -- . | head -1 | wc -l) $(git rev-list --count HEAD..@{u} 2>/dev/null || echo 0) $(git status --porcelain -- . | wc -l)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const [t, b, l] = text.trim().split(" ").map(Number);
                page.tracked = t > 0; page.behind = b || 0; page.localChanges = l || 0; page.result = "";
            }
        }
    }
    Process {
        id: pull
        workingDirectory: Quickshell.shellPath("")
        command: ["bash", "-c", "old=$(git rev-parse HEAD); out=$(git pull --ff-only --quiet 2>&1) || { echo \"$out\" | tail -1; exit 1; }; "
            + "git diff --quiet \"$old\" HEAD -- tools/shellctl || (cd tools/shellctl && cargo build --release --quiet 2>&1 | tail -1); "
            + "echo \"OK $(git rev-list --count \"$old\"..HEAD)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const ok = text.match(/OK (\d+)/);
                page.behind = 0;
                page.result = ok ? `Updated: ${ok[1]} commit${ok[1] === "1" ? "" : "s"} pulled` : "Couldn't update: " + (text.trim().split("\n")[0] || "git pull failed");
            }
        }
    }
}
