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
    description: "Super+L, after 15 minutes idle, and before sleeping."
    readonly property var lk: Config.options.lock
    property bool enrolled: false
    Process {
        running: true
        command: ["bash", "-c", "fprintd-list \"$USER\" 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: page.enrolled = text.includes("Fingerprints for user") }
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
}
