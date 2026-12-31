pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Notifications: popups, Do not disturb and each app. They always go to the notification list;
// this decides whether they show as popups and whether they make a sound (each event's sound, in Sound → System sounds).
Page {
    id: page
    title: "Notifications"
    description: "Popups, Do not disturb and each app"
    readonly property var cfg: Config.options.notifications

    // An app's summary in the list
    function summary(key) {
        const a = Notifs.appSettings(key);
        if (!a.popups) return "Only in the list (no popup)";
        return ["Popups", a.sound === "shell" ? "shell sound" : "no shell sound", a.dnd ? "shows in Do not disturb" : "hidden in Do not disturb"].join(" · ");
    }

    Section {
        SettingRow { divider: false; label: "Popup duration"; description: "Critical ones stay until closed; low priority ones go a bit sooner"
            ValueSlider { value: page.cfg.timeout; from: 2000; to: 12000; stepSize: 500; suffix: " s"; displayFactor: 0.001; decimals: 1
                onMoved: v => page.cfg.timeout = v } }
        SettingRow { label: "Popups on screen"; description: "At most this many at once; older ones go to the notification list"
            ValueSlider { value: page.cfg.maxPopups; from: 1; to: 5; stepSize: 1
                onMoved: v => page.cfg.maxPopups = Math.round(v) } }
        SettingRow { label: "Do not disturb"; description: "Popups are hidden (they still go to the notification list)"
            Switch { checked: GlobalState.doNotDisturb; onToggled: GlobalState.doNotDisturb = !GlobalState.doNotDisturb } }
        SettingRow { label: "During Do not disturb, still show"; description: "Urgent ones always. Which apps: in each app"
            Segmented {
                options: [{ value: "urgent", label: "Urgent" }, { value: "alarms", label: "+ Alarms" }, { value: "apps", label: "+ Allowed apps" }]
                value: page.cfg.dndAllow
                onPicked: v => page.cfg.dndAllow = v
            } }
        SettingRow { label: "Sound during Do not disturb"; description: "For what still shows; off: it shows silently. Urgent ones and alarms always sound"
            Switch { checked: page.cfg.dndSound; onToggled: page.cfg.dndSound = !page.cfg.dndSound } }
    }

    Section {
        icon: "apps"; title: "Apps"
        subtitle: Notifs.appKeys.length ? `${Notifs.appKeys.length} that sent notifications` : ""
        Label {
            visible: Notifs.appKeys.length === 0
            width: parent.width; topPadding: Theme.s(16); bottomPadding: Theme.s(16)
            text: "No app has sent a notification yet"; color: Theme.textDim; font.pixelSize: Theme.s(12.5)
        }
        Repeater {
            model: Notifs.appKeys
            delegate: LinkRow {
                id: appRow
                required property string modelData
                required property int index
                divider: index > 0
                label: Notifs.appName(modelData)
                badge: Notifs.playsOwn(modelData) ? "plays its own" : ""
                description: page.summary(modelData)
                lead: NotifAppIcon { app: Notifs.apps[appRow.modelData] }
                onClicked: GlobalState.settingsNavigate("notifications/app/" + encodeURIComponent(modelData))
            }
        }
    }
}
