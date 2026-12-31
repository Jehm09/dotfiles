import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// An app in Settings → Notifications (sub-page): popups, sound, Do not disturb and clearing its notifications.
Page {
    id: page
    property string arg                                   // app key (from the notifications/app/<key> route)
    readonly property string key: decodeURIComponent(arg)
    readonly property var app: Notifs.apps[key] ?? ({ name: key, recent: [] })
    readonly property var opts: Notifs.appSettings(key)
    readonly property bool own: Notifs.playsOwn(key)
    readonly property string name: Notifs.appName(key)
    readonly property int pending: Notifs.list.filter(n => Notifs.appKey(n) === key).length

    parentKey: "notifications"
    parentTitle: "Notifications"
    title: name
    titleLead: NotifAppIcon { app: page.app; size: Theme.s(36) }
    description: {
        if (!app.last) return "";
        const d = new Date(app.last), today = new Date();
        const day = d.toDateString() === today.toDateString() ? "today" : d.toLocaleDateString(Qt.locale(), "MMM d");
        const week = (app.recent ?? []).filter(t => t >= Date.now() - 7 * 86400000).length;
        return `Last notification: ${day} ${d.toLocaleTimeString(Qt.locale(), "HH:mm")} · ${week} this week`;
    }

    Section {
        SettingRow { divider: false; label: "Show popups"; description: "Off: they only go to the notification list, quietly"
            Switch { checked: page.opts.popups; onToggled: Notifs.setApp(page.key, "popups", !page.opts.popups) } }
        SettingRow {
            label: "Sound"
            description: page.own ? `${page.name} plays its own sound; the shell's would sound twice. Silence ${page.name}'s in ${page.name} itself`
                : "The shell's notification sound (Sound → System sounds)"
            Segmented {
                options: [{ value: "shell", label: "Shell sound" }, { value: "none", label: "None" }]
                value: page.opts.sound
                onPicked: v => Notifs.setApp(page.key, "sound", v)
            } }
        SettingRow { label: "During Do not disturb"; description: Config.options.notifications.dndAllow === "apps" ? "Show it anyway (e.g. a work chat)"
                : "Show it anyway (e.g. a work chat). Needs “+ Allowed apps” in Notifications"
            Switch { checked: page.opts.dnd; onToggled: Notifs.setApp(page.key, "dnd", !page.opts.dnd) } }
        SettingRow { label: "Clear its notifications"; description: page.pending ? `Removes ${page.name}'s ${page.pending} from the notification list` : "None in the notification list"
            BarButton { implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2; enabled: page.pending > 0; opacity: enabled ? 1 : 0.5
                Label { text: "Clear" } onClicked: Notifs.clearApp(page.key) } }
    }
}
