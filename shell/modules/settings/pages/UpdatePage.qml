import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Actualizaciones: paquetes pendientes y el shell. La actualización guiada (contraseña, noticias de Arch,
// pacdiff, Secure Boot, merge con end-4) sigue en el Settings viejo.
Page {
    id: page
    title: "Update"
    description: "System packages and this shell."

    Section {
        icon: "deployed_code"; title: "System packages"
        SettingRow { divider: false; label: Updates.count > 0 ? `${Updates.count} updates available` : "Up to date"; description: "Official repositories (checkupdates), checked every 30 min"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Update in terminal" }
                onClicked: Quickshell.execDetached(["bash", "-c", `${Config.options.launcher.terminal} -e bash -c 'setup update system; read -n1 -p "Done. Press a key…"'`]) } }
        SettingRow { label: "Guided update"; description: "Password prompt, Arch news, pacdiff and Secure Boot checks"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Open old Settings" } onClicked: Legacy.open("UpdateConfig") } }
    }
    Section {
        icon: "terminal"; title: "Shell"
        SettingRow { divider: false; label: "Update the shell"; description: page.shellStatus
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: page.behind > 0 ? Theme.primary : Theme.layer2
                enabled: !page.busy && page.tracked
                Label { text: page.busy ? "Working…" : page.behind > 0 ? "Update" : "Check again"; color: page.behind > 0 ? Theme.onPrimary : Theme.text }
                onClicked: page.behind > 0 ? pull.running = true : check.running = true } }
        SettingRow { label: "New end-4 commits"; description: "A heads-up when end-4 changes something worth copying"; pending: true
            Switch { checked: false } }
    }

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
    Component.onCompleted: check.running = true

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
