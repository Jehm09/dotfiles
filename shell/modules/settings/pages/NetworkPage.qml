import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.modules.sidebar
import qs.modules.settings.widgets

// Wi-Fi y Bluetooth: las mismas listas del sidebar, más grandes.
Page {
    title: "Network"
    description: "Wi-Fi networks and Bluetooth devices. Unknown secured networks ask for the password right there."

    Section {
        icon: "wifi"; title: "Wi-Fi"
        Item {
            width: parent.width; height: Theme.s(380)
            WifiPage { anchors.fill: parent; showBack: false; title: "Networks" }
        }
    }
    Section {
        icon: "bluetooth"; title: "Bluetooth"
        Item {
            width: parent.width; height: Theme.s(300)
            BluetoothPage { anchors.fill: parent; showBack: false; title: "Devices" }
        }
    }
    Section {
        icon: "settings_ethernet"; title: "Advanced"
        SettingRow {
            divider: false
            label: "Connection editor"
            description: "VPNs, static IPs, wired profiles (NetworkManager)"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                Label { text: "Open" } onClicked: Quickshell.execDetached(["nm-connection-editor"]) }
        }
    }
}
