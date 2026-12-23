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
            text: "Secure Boot: Linux won't boot until these are fixed. Before rebooting, run `sudo sbctl sign-all` for unsigned files and `sudo limine-refresh` for limine.conf:\n"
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
                Icon { visible: !Updates.checking; text: "refresh"; size: Theme.s(17); anchors.verticalCenter: parent.verticalCenter }
                Spinner { visible: Updates.checking; size: Theme.s(17); anchors.verticalCenter: parent.verticalCenter }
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
                    color: updateBtn.can && Updates.count > 0 ? Theme.textOnPrimary : Theme.text }
                Label { anchors.verticalCenter: parent.verticalCenter
                    text: Updates.busy ? "Running…" : Updates.upToDate ? "Up to date" : "Update"
                    color: updateBtn.can && Updates.count > 0 ? Theme.textOnPrimary : Theme.text }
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
                    Label { text: Updates.authState === "checking" ? "Checking…" : "Update"; color: Theme.textOnPrimary } }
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
        // Resultado de la última actualización (queda hasta revisar o actualizar a mano)
        Notice { visible: ShellRepo.result !== ""; text: ShellRepo.result
            icon: ShellRepo.resultFailed ? "error" : "check_circle"; tone: ShellRepo.resultFailed ? Theme.error : Theme.ok
            action: ShellRepo.resultFailed && !!ShellRepo.run?.log ? "Open log" : ""; onActed: ShellRepo.openLog() }
        SettingRow { divider: false; label: "Update the shell"; description: page.shellStatus
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: ShellRepo.behind > 0 && !page.busy ? Theme.primary : Theme.layer2
                enabled: !page.busy && ShellRepo.tracked
                Label { text: ShellRepo.checking ? "Checking…" : ShellRepo.behind > 0 ? "Update" : "Check again"
                    color: ShellRepo.behind > 0 && !page.busy ? Theme.textOnPrimary : Theme.text }
                onClicked: ShellRepo.behind > 0 ? ShellRepo.pull() : ShellRepo.checkAgain() } }
        ShellUpdateProgress {}
        // Lo que subiste desde otro equipo, el más nuevo primero
        Column {
            visible: ShellRepo.behind > 0 && !ShellRepo.pulling
            width: parent.width
            leftPadding: Theme.s(4)
            bottomPadding: Theme.s(6)
            spacing: Theme.s(3)
            Repeater {
                id: commitList
                model: ShellRepo.commits.slice(0, 12)
                Row {
                    id: commitRow
                    required property var modelData
                    // Ancho de la tarjeta (no de la página): si no, el asunto largo se salía del cuadro
                    width: commitList.parent.width - commitList.parent.leftPadding
                    spacing: Theme.s(10)
                    Label { id: commitHash; width: Theme.s(56); text: commitRow.modelData.hash; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); color: Theme.primary }
                    Label { id: commitDate; width: Theme.s(64); text: new Date(commitRow.modelData.time).toLocaleDateString(Qt.locale(), "d MMM"); font.pixelSize: Theme.s(11.5); color: Theme.textDim }
                    Label { width: commitRow.width - commitHash.width - commitDate.width - 2 * commitRow.spacing; text: commitRow.modelData.subject; font.pixelSize: Theme.s(12); elide: Text.ElideRight }
                }
            }
            Label { visible: ShellRepo.behind > 12; text: `…and ${ShellRepo.behind - 12} more`; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
        }
        SettingRow { label: "Notify me"; description: "Checks GitHub every 6 hours and tells you once when there are new commits (pushed from another computer)"
            Switch { checked: Config.options.updates.repoNotify; onToggled: Config.options.updates.repoNotify = !Config.options.updates.repoNotify } }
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

    // ---- el shell vive en el repo dotfiles: estado frente a GitHub y `git pull` (services/ShellRepo.qml) ----
    readonly property bool busy: ShellRepo.checking || ShellRepo.pulling
    readonly property string shellStatus: ShellRepo.pulling ? "Updating…" : ShellRepo.checking ? "Checking GitHub…"
        : !ShellRepo.tracked ? "shell/ isn't committed to the dotfiles repo yet: commit and push it first"
        : (ShellRepo.behind > 0 ? `${ShellRepo.behind} new commit${ShellRepo.behind > 1 ? "s" : ""} on GitHub` : "Up to date with GitHub")
          + (ShellRepo.fetched ? "" : " (offline, last known)")
          + (ShellRepo.localChanges > 0 ? ` · ${ShellRepo.localChanges} local change${ShellRepo.localChanges > 1 ? "s" : ""} not pushed` : "")
    Component.onCompleted: ShellRepo.check()
}
