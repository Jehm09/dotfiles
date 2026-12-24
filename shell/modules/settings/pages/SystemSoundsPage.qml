pragma ComponentBehavior: Bound
import QtQuick
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Sound → System sounds (sub-page): what the shell plays, with its volume and theme. Each event
// with ▶ to hear it (plays even when off) and its switch. Each app's sound goes in Notifications.
Page {
    id: page
    parentKey: "sound"
    parentTitle: "Sound"
    title: "System sounds"
    description: "What the shell plays, and for which apps"
    readonly property var cfg: Config.options.sound.system
    readonly property var groups: [...new Set(SystemSounds.events.map(e => e.group))]
    // "elementary has 4 of 10 sounds · the rest come from Freedesktop"
    readonly property string themeSummary: {
        const c = SystemSounds.coverage, name = SystemSounds.themeName(cfg.theme);
        if (c.own === c.total) return `${name} has all ${c.total} sounds`;
        const others = [...new Set(SystemSounds.slots.map(([k, o]) => SystemSounds.source(k, o)?.theme)
            .filter(t => t && t !== cfg.theme))].map(t => SystemSounds.themeName(t));
        return `${name} has ${c.own} of ${c.total} sounds` + (others.length ? ` · the rest come from ${others.join(", ")}` : "");
    }
    // Leaving the page stops what's playing; entering looks for new themes
    Component.onCompleted: SystemSounds.rescan()
    Component.onDestruction: SystemSounds.stopPreview()

    Section {
        SettingRow { divider: false; label: "System sounds"; description: "Turn every shell sound on or off"
            Switch { checked: page.cfg.enabled; onToggled: page.cfg.enabled = !page.cfg.enabled } }
        SettingRow { label: "Volume"; description: "Separate from music and apps; while a sound plays it is in the volume mixer"
            ValueSlider { value: page.cfg.volume; from: 0.05; to: 1; stepSize: 0.05; suffix: "%"; displayFactor: 100; live: false
                onMoved: v => { page.cfg.volume = v; SystemSounds.preview("notification", false, true); } } }
        // Installed themes (/usr/share/sounds, ~/.local/share/sounds); what the chosen one lacks comes from the others
        // A single control loaded: the hidden one also took width and pushed the dropdown to the middle of the row
        SettingRow { label: "Sound theme"; description: page.themeSummary
            Loader { sourceComponent: SystemSounds.installed.length <= 3 ? themeSegmented : themeDropdown } }
        Component { id: themeSegmented
            Segmented {
                options: SystemSounds.installed.map(t => ({ value: t.id, label: t.name }))
                value: page.cfg.theme
                onPicked: v => { page.cfg.theme = v; SystemSounds.preview("notification", false, true); }
            } }
        Component { id: themeDropdown
            Dropdown {
                minWidth: Theme.s(180)
                options: SystemSounds.installed.map(t => ({ value: t.id, label: t.name }))
                value: page.cfg.theme
                onPicked: v => { page.cfg.theme = v; SystemSounds.preview("notification", false, true); }
            } }
    }

    // A group: small uppercase title and its card of events
    Repeater {
        model: page.groups
        delegate: Column {
            id: group
            required property string modelData
            width: parent.width
            spacing: Theme.s(8)
            opacity: page.cfg.enabled ? 1 : 0.5
            Label { text: group.modelData.toUpperCase(); color: Theme.textDim; font.pixelSize: Theme.s(10.5); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8) }
            Section {
                Repeater {
                    model: SystemSounds.events.filter(e => e.group === group.modelData)
                    delegate: Item {
                        id: ev
                        required property var modelData
                        required property int index
                        // Where each variant comes from: { theme, name, path } or null if no theme has it
                        readonly property var labels: modelData.labels ?? [""]
                        readonly property var sources: labels.map((l, i) => SystemSounds.source(modelData.key, i === 1))
                        readonly property bool missing: sources.some(f => !f)
                        // Amber: from another theme; red: no theme has it. With variants it says which one
                        readonly property string notice: {
                            const parts = labels.map((l, i) => {
                                const f = sources[i];
                                const what = !f ? "no theme has it" : f.theme !== page.cfg.theme ? "from " + SystemSounds.themeName(f.theme) : "";
                                return { l, what };
                            }).filter(p => p.what);
                            if (parts.length === 0) return "";
                            if (parts.length === labels.length && new Set(parts.map(p => p.what)).size === 1)
                                return parts[0].what === "no theme has it" ? "No theme has this sound" : "From " + parts[0].what.slice(5);
                            return parts.map(p => `${p.l}: ${p.what}`).join(" · ");
                        }
                        width: parent.width
                        height: Math.max(Theme.s(54), evText.implicitHeight + Theme.s(18))
                        Rectangle { visible: ev.index > 0; width: parent.width; height: 1; color: Theme.line }
                        Rectangle {
                            id: evIcon
                            width: Theme.s(32); height: width; radius: Theme.s(9)
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.layer3
                            Icon { anchors.centerIn: parent; text: ev.modelData.icon; size: Theme.s(17); color: Theme.textDim }
                        }
                        Column {
                            id: evText
                            anchors { left: evIcon.right; leftMargin: Theme.s(12); right: play.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                            spacing: Theme.s(2)
                            Label { text: ev.modelData.title; color: Theme.text; font.pixelSize: Theme.s(13.5); font.weight: Font.Medium }
                            Label { width: parent.width; text: ev.modelData.sub; color: Theme.textDim; font.pixelSize: Theme.s(12); wrapMode: Text.WordWrap; elide: Text.ElideNone }
                            Item { visible: ev.notice !== ""; width: 1; height: Theme.s(3) }
                            Rectangle {
                                visible: ev.notice !== ""
                                readonly property color tone: ev.missing ? Theme.error : Theme.warn
                                width: noticeRow.implicitWidth + Theme.s(14); height: Theme.s(20); radius: height / 2
                                color: Qt.rgba(tone.r, tone.g, tone.b, 0.14)
                                Row {
                                    id: noticeRow
                                    x: Theme.s(6); anchors.verticalCenter: parent.verticalCenter
                                    spacing: Theme.s(4)
                                    Icon { text: ev.missing ? "block" : "swap_horiz"; size: Theme.s(13); color: parent.parent.tone; anchors.verticalCenter: parent.verticalCenter }
                                    Label { text: ev.notice; font.pixelSize: Theme.s(11); font.weight: Font.Medium; color: parent.parent.tone; anchors.verticalCenter: parent.verticalCenter }
                                }
                            }
                        }
                        // ▶ per variant (connected / disconnected); while playing, ■ to stop it
                        Row {
                            id: play
                            anchors { right: evSwitch.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                            spacing: Theme.s(6)
                            Repeater {
                                model: ev.labels
                                delegate: BarButton {
                                    id: pb
                                    required property string modelData
                                    required property int index
                                    readonly property bool playing: SystemSounds.previewing === ev.modelData.key + (index === 1 ? "-off" : "")
                                    implicitHeight: Theme.s(30)
                                    padding: Theme.s(modelData ? 10 : 6)
                                    baseColor: playing ? Theme.primaryContainer : Theme.layer3
                                    border.width: 1; border.color: playing ? Theme.primary : Theme.line
                                    readonly property var src: ev.sources[index]
                                    enabled: !!src
                                    opacity: src ? 1 : 0.4
                                    // The exact file that plays
                                    tooltip: playing ? "Stop" : src ? `${src.name} · ${SystemSounds.themeName(src.theme)}` : "No sound"
                                    Icon { text: pb.playing ? "stop" : "play_arrow"; fill: pb.playing; size: Theme.s(17)
                                        color: pb.playing ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                    Label { visible: pb.modelData !== ""; text: pb.modelData; font.pixelSize: Theme.s(12)
                                        color: pb.playing ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                                    onClicked: SystemSounds.preview(ev.modelData.key, pb.index === 1)
                                }
                            }
                        }
                        Switch {
                            id: evSwitch
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            checked: page.cfg.events[ev.modelData.key]
                            onToggled: page.cfg.events[ev.modelData.key] = !page.cfg.events[ev.modelData.key]
                        }
                    }
                }
            }
        }
    }

    // Each app's sound (Discord, Telegram… play their own) is chosen with the rest of that app's settings
    Section {
        icon: "apps"; title: "Apps"
        LinkRow {
            divider: false
            icon: "notifications"
            label: "Sound of each app"
            description: "Apps like Discord or Telegram play their own; choose per app in Notifications"
            onClicked: GlobalState.settingsNavigate("notifications")
        }
    }
}
