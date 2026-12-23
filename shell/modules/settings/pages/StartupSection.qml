pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.modules.settings.widgets

// Settings → Performance → Startup (mockup 32): cuánto tardó el último arranque, en qué se fue el tiempo y qué se
// puede acelerar. Lee scripts/system/startup.py info (sin contraseña); los cambios piden la contraseña acá mismo.
Column {
    id: root
    width: parent?.width ?? 0
    spacing: Theme.s(8)

    readonly property string script: Paths.scripts + "/system/startup.py"
    property var info: null
    readonly property var phases: info?.phases ?? {}
    readonly property var segments: [
        { key: "firmware", label: "Firmware (BIOS)", tone: "#e0af68" }, { key: "loader", label: "GRUB", tone: "#bb9af7" },
        { key: "kernel", label: "Kernel", tone: "#7dcfff" }, { key: "initrd", label: "Initrd", tone: "#7aa2f7" },
        { key: "userspace", label: "System", tone: "#9ece6a" }]
    // Qué consejos aplican (no se mira `visible` de las filas: dentro de una sección oculta siempre da false)
    readonly property bool showBios: (phases.firmware ?? 0) > 8
    readonly property bool showGrub: info?.grubTimeout !== null && info?.grubTimeout !== undefined
    readonly property bool showSwap: !!info?.swap && info.swap.wait >= 2
    readonly property bool showDocker: !!info?.dockerAtBoot
    readonly property bool anyTip: showBios || showGrub || showSwap || showDocker
    function s(n) { return n >= 60 ? `${Math.floor(n / 60)} min ${Math.round(n % 60)} s` : `${Number(n).toFixed(1)} s`; }
    function ms(n) { return n >= 1000 ? s(n / 1000) : `${n} ms`; }

    Process {
        id: infoProc
        command: ["python3", "-B", root.script, "info"]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { root.info = JSON.parse(text); } catch (e) {} } }
    }

    // Cambios con contraseña: { args, label }; exit 3 = contraseña incorrecta
    property var pending: null
    property string error: ""
    property string pass: ""
    function ask(args, label) { pending = { args: args, label: label }; error = ""; passBox.input.forceActiveFocus(); }
    function submit() {
        if (actProc.running || passBox.text.length === 0 || !pending) return;
        pass = passBox.text;
        passBox.text = "";
        actProc.command = ["bash", "-c",
            'IFS= read -r pw; printf "%s\\n" "$pw" | sudo -k -S -p "" -v 2>/dev/null || exit 3; printf "%s\\n" "$pw" | sudo -S -p "" -- python3 -B "$@"',
            "bash", script, ...pending.args];
        actProc.stdinEnabled = true;
        actProc.running = true;
    }
    Process {
        id: actProc
        onRunningChanged: {
            if (!running) return;
            write(root.pass + "\n");
            root.pass = "";
            stdinEnabled = false;
        }
        onExited: code => {
            root.error = code === 0 ? "" : code === 3 ? "Wrong password" : `Couldn't change it (exit code ${code})`;
            if (code === 0) root.pending = null;
            infoProc.running = true;
        }
    }

    component Title: Label {
        topPadding: Theme.s(6)
        font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8); font.capitalization: Font.AllUppercase
        color: Theme.textDim
    }

    Title { text: "Startup" }
    // ---- total y tramos ----
    Rectangle {
        width: parent.width
        implicitHeight: totalCol.implicitHeight + Theme.s(28)
        radius: Theme.radiusCard; color: Theme.layer1
        border.width: 1; border.color: Theme.line
        Column {
            id: totalCol
            x: Theme.s(16); y: Theme.s(14)
            width: parent.width - Theme.s(32)
            spacing: Theme.s(10)
            Item {
                width: parent.width; height: totalLabel.implicitHeight
                Row {
                    spacing: Theme.s(12)
                    Label { id: totalLabel; text: root.info ? `${root.info.total.toFixed(1)} s` : "…"; color: Theme.textHi; font.pixelSize: Theme.s(24); font.weight: Font.DemiBold }
                    Label {
                        anchors.baseline: totalLabel.baseline
                        text: root.info ? "from power on to the desktop · last boot, " + (new Date(root.info.bootedAt).toDateString() === new Date().toDateString()
                            ? "today " + Qt.formatTime(new Date(root.info.bootedAt), "HH:mm") : Qt.locale("en_US").toString(new Date(root.info.bootedAt), "d MMM HH:mm")) : ""
                        color: Theme.textDim; font.pixelSize: Theme.s(12)
                    }
                }
                Label {
                    anchors { right: parent.right; bottom: parent.bottom; bottomMargin: Theme.s(4) }
                    readonly property var h: root.info?.history ?? []
                    visible: h.length > 1
                    text: `Last ${h.length} boots: ${Math.floor(Math.min(...h))}–${Math.ceil(Math.max(...h))} s`
                    color: Theme.textDim; font.pixelSize: Theme.s(12)
                }
            }
            Row {
                width: parent.width; height: Theme.s(26)
                Repeater {
                    model: root.segments
                    Rectangle {
                        required property var modelData
                        required property int index
                        readonly property real v: root.phases[modelData.key] ?? 0
                        width: root.info ? parent.width * v / root.info.total : 0; height: parent.height
                        color: modelData.tone
                        topLeftRadius: index === 0 ? Theme.radiusSmall : 0; bottomLeftRadius: topLeftRadius
                        topRightRadius: index === root.segments.length - 1 ? Theme.radiusSmall : 0; bottomRightRadius: topRightRadius
                        Label { anchors.centerIn: parent; visible: parent.width > implicitWidth + Theme.s(8); text: root.s(parent.v)
                            color: "#16161e"; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold }
                    }
                }
            }
            Row {
                spacing: Theme.s(16)
                Repeater {
                    model: root.segments
                    Row {
                        required property var modelData
                        spacing: Theme.s(6)
                        Rectangle { width: Theme.s(9); height: width; radius: Theme.s(2); color: parent.modelData.tone; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: parent.modelData.label; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
        }
    }

    // ---- qué se puede acelerar ----
    Title { text: "What you can speed up"; visible: root.anyTip }
    Section {
        id: tips
        visible: root.anyTip
        SettingRow {
            id: biosTip
            property bool open: false
            divider: false
            visible: root.showBios
            icon: "memory"
            label: `BIOS: ${root.s(root.phases.firmware ?? 0)}`
            description: open
                ? "In the BIOS (Del at power on): Ai Tweaker → DRAM Timing Control → Memory Context Restore → Enabled. If it's unstable, also try Power Down Enable. Save with F10."
                : "AM5 boards retrain the memory on every boot. In the BIOS, turning on Memory Context Restore usually cuts this to 5–8 s. You change it there; the shell can't."
            ActionButton { icon: biosTip.open ? "expand_less" : "help"; text: biosTip.open ? "Less" : "How"; onClicked: biosTip.open = !biosTip.open }
        }
        SettingRow {
            id: grubTip
            visible: root.showGrub
            icon: "timer"
            label: `GRUB menu waits ${root.info?.grubTimeout ?? 0} s`
            description: "For choosing Windows. 2 s is usually enough; you can still press a key to stop it. Changing it asks for your password"
            Segmented {
                options: [{ value: 1, label: "1 s" }, { value: 2, label: "2 s" }, { value: 5, label: "5 s" }]
                value: root.pending?.args[0] === "grub-timeout" ? Number(root.pending.args[1]) : root.info?.grubTimeout
                onPicked: v => { if (v !== root.info?.grubTimeout) root.ask(["grub-timeout", String(v)], `GRUB waits ${v} s`); else root.pending = null; }
            }
        }
        SettingRow {
            id: swapTip
            readonly property var sw: root.info?.swap ?? null
            visible: root.showSwap
            icon: "hard_drive"
            label: sw?.fixed ? `Webcam fix on · the swap disk waited ${sw?.wait} s this boot` : `Waiting ${sw?.wait ?? 0} s for the swap disk`
            description: !sw ? "" : sw.fixed
                ? "If it's still high after the next restart, the webcam wasn't the cause: turn the fix off."
                : sw.webcam
                ? "Linux finds the disks only after the Razer Kiyo Pro's microphone answers, and it hangs ~6 s asking its sample rate. A driver option skips that question (the mic keeps working). Takes effect on the next restart"
                : `Linux waits for ${sw.device} before going on.`
            Switch {
                visible: !!(swapTip.sw?.webcam || swapTip.sw?.fixed)
                checked: root.pending?.args[0] === "webcam-fix" ? root.pending.args[1] === "on" : !!swapTip.sw?.fixed
                onToggled: {
                    const want = !(swapTip.sw?.fixed);
                    if (root.pending?.args[0] === "webcam-fix") root.pending = null;
                    else root.ask(["webcam-fix", want ? "on" : "off"], want ? "Turn on the webcam fix" : "Turn off the webcam fix");
                }
            }
        }
        SettingRow {
            id: dockerTip
            visible: root.showDocker
            icon: "deployed_code"
            label: `Docker starts at boot` + (root.info?.dockerMs ? ` (${root.ms(root.info.dockerMs)})` : "")
            description: "It could start the first time you use it instead"
            Switch {
                checked: root.pending?.args[0] === "docker"
                onToggled: { if (root.pending?.args[0] === "docker") root.pending = null; else root.ask(["docker", "on-demand"], "Start Docker on first use"); }
            }
        }
        // Contraseña para el cambio elegido
        Row {
            visible: root.pending !== null
            spacing: Theme.s(6)
            bottomPadding: Theme.s(10)
            TextBox {
                id: passBox
                width: Theme.s(280)
                placeholder: "Password for sudo"
                input.echoMode: TextInput.Password
                enabled: !actProc.running
                error: root.error !== ""
                onAccepted: root.submit()
                input.Keys.onEscapePressed: root.pending = null
            }
            ActionButton { text: "Cancel"; onClicked: root.pending = null }
            ActionButton { primary: true; enabled: !actProc.running; onClicked: root.submit()
                text: actProc.running ? "Applying…" : (root.pending?.label ?? "Apply") }
            Label { visible: root.error !== ""; text: root.error; color: Theme.error; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // ---- servicios más lentos ----
    Title { text: "Slowest services"; visible: (root.info?.slowest ?? []).length > 0 }
    Rectangle {
        visible: (root.info?.slowest ?? []).length > 0
        width: parent.width
        implicitHeight: slowCol.implicitHeight + Theme.s(24)
        radius: Theme.radiusCard; color: Theme.layer1
        border.width: 1; border.color: Theme.line
        Column {
            id: slowCol
            x: Theme.s(16); y: Theme.s(12)
            width: parent.width - Theme.s(32)
            spacing: Theme.s(6)
            Label { width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone; color: Theme.textHi; font.pixelSize: Theme.s(12.5)
                text: (root.info?.slowest ?? []).map(i => `${i.unit} ${root.ms(i.ms)}`).join(" · ") }
            Label { visible: (root.info?.later ?? []).length > 0; width: parent.width; wrapMode: Text.WordWrap; elide: Text.ElideNone
                color: Theme.textDim; font.pixelSize: Theme.s(12)
                text: "Not counted: " + (root.info?.later ?? []).map(i => `${i.unit} (${root.ms(i.ms)})`).join(", ")
                    + " ran in the background after login and didn't slow the boot." }
        }
    }
}
