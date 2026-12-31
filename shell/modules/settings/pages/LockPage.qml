import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

Page {
    id: page
    title: "Lock screen"
    description: "Super+L, after 15 minutes idle, and before sleeping. Super+Ctrl+L also turns off the screens and lights."
    readonly property var lk: Config.options.lock
    property bool enrolled: false
    Process {
        running: true
        command: ["bash", "-c", "fprintd-list \"$USER\" 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: page.enrolled = text.includes("Fingerprints for user") }
    }

    // Your picture: Settings, controls, lock screen, login screen and polkit; without a picture, the initial
    readonly property var user: Config.options.user
    Process {
        id: picker
        command: ["zenity", "--file-selection", "--title=Your picture", "--file-filter=Images and GIFs | *.gif *.png *.jpg *.jpeg *.webp"]
        stdout: StdioCollector { onStreamFinished: { const p = text.trim(); if (p.startsWith("/")) cropModal.openFor(p); } }
    }
    Process { id: removeProc; command: [Paths.scripts + "/user/picture.sh", "remove"] }
    AvatarCropModal { id: cropModal }
    Section {
        icon: "account_circle"; title: "You"
        Item {
            // label/description/divider: so search finds and highlights it like a SettingRow
            readonly property string label: "Your picture"
            readonly property string description: "Settings, controls, lock and login screens · a GIF plays"
            readonly property bool divider: false
            width: parent.width; height: Theme.s(76)
            Avatar {
                id: pic
                x: Theme.s(4); anchors.verticalCenter: parent.verticalCenter
                width: Theme.s(52); height: width
                Rectangle {
                    anchors.fill: parent; radius: Theme.s(13); color: Theme.primaryContainer
                    Label { anchors.centerIn: parent; text: (Quickshell.env("USER") || "?")[0].toUpperCase(); color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold; font.pixelSize: Theme.s(20) }
                }
            }
            Column {
                anchors { left: pic.right; leftMargin: Theme.s(14); right: picButtons.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                spacing: Theme.s(2)
                Label { width: parent.width; text: "Your picture"; color: Theme.text; font.weight: Font.Medium }
                Label { width: parent.width; text: parent.parent.description; color: Theme.textDim; font.pixelSize: Theme.s(12); elide: Text.ElideRight }
            }
            Row {
                id: picButtons
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(6)
                ActionButton { visible: page.user.source !== "" && page.user.picture !== ""; icon: "crop"; text: "Adjust…"
                    onClicked: cropModal.openFor(page.user.source, page.user.crop) }
                ActionButton { icon: "folder_open"; text: "Choose…"; enabled: !picker.running; onClicked: picker.running = true }
                ActionButton { visible: page.user.picture !== ""; icon: "delete"; text: ""
                    onClicked: { page.user.picture = ""; page.user.source = ""; page.user.crop = {}; removeProc.running = true; } }
            }
        }
        SettingRow { label: "GIF"; description: "Moving everywhere, or only on the lock screen (elsewhere, the first frame)"
            Segmented { value: page.user.gif; onPicked: v => page.user.gif = v
                options: [{ value: "always", label: "Always" }, { value: "lock", label: "Only on lock" }] } }
    }
    Section {
        icon: "lock"; title: "Unlock"
        SettingRow { divider: false; label: "Fingerprint"; description: page.enrolled ? "Touch the sensor or type your password" : "No fingerprints enrolled (fprintd-enroll)"
            Switch { checked: page.lk.fingerprint; onToggled: page.lk.fingerprint = !page.lk.fingerprint } }
        SettingRow { label: "Unlock keyring"; description: "Opens the GNOME keyring with the same password"
            Switch { checked: page.lk.unlockKeyring; onToggled: page.lk.unlockKeyring = !page.lk.unlockKeyring } }
    }
    Section {
        icon: "blur_on"; title: "Look"
        SettingRow { divider: false; label: "Blurred wallpaper"
            Switch { checked: page.lk.blur; onToggled: page.lk.blur = !page.lk.blur } }
        SettingRow { label: "Clock"; description: "Same style as the desktop clock (Background)"
            Label { text: Config.options.background.clock.style === "digital" ? "Digital" : "Clock"; color: Theme.textDim } }
        SettingRow { label: "Preview"; description: "Shows the lock screen without locking. Esc closes it."
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Preview" } onClicked: GlobalState.lockPreview = true } }
    }
    // Login screen (greetd): sysc-greet or this same screen (greeter.qml). The greeter's Lua reads it at startup
    Section {
        icon: "login"; title: "Login screen"
        Component.onCompleted: GreeterSync.checkInstall()
        SettingRow { divider: false; label: "Greeter"; description: "The first login after booting always asks for the password: it also unlocks the keyring"
            Segmented { value: GreeterSync.greeter; onPicked: v => GreeterSync.set("greeter", v)
                options: [{ value: "quickshell", label: "Same as lock screen", icon: "lock" }, { value: "sysc", label: "sysc-greet", icon: "terminal" }] } }
        SettingRow { label: "Show it on"; description: "Main = first monitor in Display order. Monitors disabled in Display stay off"
            Segmented { value: GreeterSync.monitors; onPicked: v => GreeterSync.set("monitors", v)
                options: [{ value: "main", label: "Main monitor", icon: "desktop_windows" }, { value: "all", label: "All monitors", icon: "desktop_landscape" }] } }
        SettingRow {
            visible: GreeterSync.greeter === "quickshell"
            label: "Install"
            description: GreeterSync.installError !== "" ? GreeterSync.installError
                : GreeterSync.installState === "installing" ? "Installing…"
                : GreeterSync.installState === "missing" ? "Not installed yet: the login screen falls back to sysc-greet"
                : GreeterSync.installState === "stale" ? "The shell changed since it was installed: update it so the login screen matches"
                : GreeterSync.installState === "ready" ? "Installed. Changes apply on the next login" : "Checking…"
            ActionButton {
                visible: GreeterSync.installState === "missing" || GreeterSync.installState === "stale"
                icon: "download"; text: GreeterSync.installState === "stale" ? "Update" : "Install"
                onClicked: GreeterSync.install()
            }
        }
    }
}
