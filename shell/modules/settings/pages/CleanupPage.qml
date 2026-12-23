pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Disks: arriba la salud de cada disco (DiskHealthSection.qml). Abajo Cleanup: mide lo que se acumula
// (cachés de paquetes, compilaciones, Docker, volcados…), marca qué tan seguro es
// borrar cada cosa y lo borra mostrando antes exactamente qué. Mide y borra scripts/system/cleanup.py (services/Cleanup.qml).
Page {
    id: page
    title: "Disks"
    description: "How healthy each drive is and what fills them. Nothing is deleted without showing you what first."

    readonly property var items: Cleanup.items
    readonly property var groups: [
        { key: "safe", title: "Safe · refill only if needed" },
        { key: "review", title: "Review · you decide (off by default)" },
        { key: "no", title: "Not recommended" }
    ]
    readonly property var tags: ({ safe: ["Safe", Theme.ok], review: ["Review", Theme.warn], no: ["Not recommended", Theme.textDim] })
    readonly property var icons: ({ pkgcache: "inventory_2", paru: "construction", yay: "construction", mise: "history", coredumps: "bug_report",
        journal: "receipt_long", trash: "delete", docker: "deployed_code", dev: "code", orphans: "package_2", steam: "sports_esports", browsers: "public" })
    readonly property var labels: ({ pkgcache: "Package cache", paru: "AUR builds (paru)", yay: "AUR builds (yay)", mise: "Old tool versions (mise)",
        coredumps: "Crash dumps", journal: "System logs", trash: "Trash and thumbnails", docker: "Docker: build cache and unused images",
        dev: "Developer caches", orphans: "Packages nothing needs", steam: "Steam shader cache", browsers: "Browser caches" })

    readonly property var shortLabels: ({ pkgcache: "Package cache", paru: "paru", yay: "yay", mise: "mise", coredumps: "Crash dumps",
        journal: "System logs", trash: "Trash, thumbnails", docker: "Docker", dev: "Dev caches", orphans: "Packages", steam: "Steam shaders", browsers: "Browsers" })

    function describe(id) {
        const it = items[id] ?? {};
        switch (id) {
        case "pkgcache": return `${(it.total ?? 0).toLocaleString(Qt.locale("en_US"), "f", 0)} downloaded packages. Keeps the last 2 versions of each, so you can still go back after a bad update`;
        case "paru": return "Sources and build folders of AUR packages already installed";
        case "yay": return "Sources and build folders of AUR packages already installed";
        case "mise": return it.active ? "mise is still active in your fish config, so its tools may be in use" : "You moved to asdf; mise's installs and cache are unused";
        case "coredumps": return "Saved when an app crashes; only useful to debug that crash";
        case "journal": return "Keeps the last 2 weeks";
        case "trash": return "Files you already deleted and picture previews";
        case "docker": return it.error ?? "Not used by any container. Work images download again when needed (slow on first run)";
        case "dev": return (it.parts ?? []).filter(p => p.size >= 50 * 1024 ** 2).map(p => `${p.name} ${Cleanup.size(p.size)}`).join(" · ") + " — projects download them again";
        case "orphans": return `${it.count ?? 0} packages installed as dependencies of something you removed`;
        case "steam": return "Games stutter while they rebuild it";
        case "browsers": return "They fill again in days; pages load slower meanwhile"
            + ((it.running ?? []).length > 0 ? ` · close ${page.browserNames(it.running)} first` : "");
        }
        return "";
    }
    function browserNames(list) { return list.map(b => ({ brave: "Brave", chrome: "Chrome", chromium: "Chromium", firefox: "Firefox" })[b] ?? b).join(", "); }
    // Línea de cada cosa en el diálogo de confirmación
    function what(id) {
        const it = items[id] ?? {};
        switch (id) {
        case "pkgcache": return `${it.count ?? 0} old versions (keeps 2 each)`;
        case "paru": return `${it.count ?? 0} build folders`;
        case "yay": return "~/.cache/yay";
        case "mise": return "~/.local/share/mise, ~/.cache/mise";
        case "coredumps": return `${it.count ?? 0} files`;
        case "journal": return "older than 2 weeks";
        case "trash": return "";
        case "docker": return "build cache, images no container uses";
        case "dev": return (it.parts ?? []).map(p => p.name).join(", ");
        case "orphans": return page.orphansChosen.join(" ");
        case "steam": return "Steam/steamapps/shadercache";
        case "browsers": return "browser cache folders in ~/.cache";
        }
        return "";
    }

    // Selección: lo seguro marcado por defecto; los huérfanos desmarcados en la lista se conservan
    property var picked: ({})
    property var keepOrphans: []
    property bool showOrphans: false
    function isChecked(id) { return (items[id]?.size ?? 0) > 0 && (picked[id] ?? Cleanup.group(id) === "safe"); }
    function toggle(id) { const p = Object.assign({}, picked); p[id] = !isChecked(id); picked = p; }
    readonly property var orphanPackages: items.orphans?.packages ?? []
    readonly property var orphansChosen: orphanPackages.map(p => p.name).filter(n => !keepOrphans.includes(n))
    function sizeOf(id) {
        return id === "orphans" ? orphanPackages.filter(p => !keepOrphans.includes(p.name)).reduce((a, p) => a + p.size, 0) : (items[id]?.size ?? 0);
    }
    readonly property var chosen: { picked; keepOrphans; return Cleanup.present.filter(id => isChecked(id) && !(id === "orphans" && orphansChosen.length === 0)); }
    readonly property real chosenTotal: chosen.reduce((a, id) => a + sizeOf(id), 0)
    readonly property bool needsPassword: chosen.some(id => Cleanup.rootIds.includes(id))

    Component.onCompleted: Cleanup.measureIfStale()

    // El campo se vacía apenas se envía; el diálogo se cierra cuando la limpieza arranca
    function submitClean() {
        if (Cleanup.authState === "checking") return;
        if (needsPassword && cleanPass.text.length === 0) { cleanPass.input.forceActiveFocus(); return; }
        const pw = cleanPass.text;
        cleanPass.text = "";
        Cleanup.startClean(chosen, orphansChosen, pw);
    }
    Connections { target: Cleanup; function onLaunched() { confirm.close(); } }
    property bool hookAsking: false
    function submitHook() {
        if (Cleanup.hookBusy || hookPass.text.length === 0) return;
        const pw = hookPass.text;
        hookPass.text = "";
        Cleanup.setHook(!Cleanup.hookInstalled, pw);
    }
    // Cuando el hook cambió (o falló con otra cosa que la contraseña), se cierra la fila
    Connections { target: Cleanup; function onHookInstalledChanged() { page.hookAsking = false; } }

    component CheckMark: Rectangle {
        property bool checked
        width: Theme.s(18); height: width; radius: Theme.s(4)
        color: checked ? Theme.primary : "transparent"
        border.width: checked ? 0 : Theme.s(1.5); border.color: Theme.outline
        Icon { anchors.centerIn: parent; visible: parent.checked; text: "check"; size: Theme.s(15); color: Theme.textOnPrimary }
    }
    component Tag: Rectangle {
        property string text
        property color tone
        height: Theme.s(18); width: tagLabel.implicitWidth + Theme.s(14); radius: Theme.s(5)
        color: Qt.rgba(tone.r, tone.g, tone.b, 0.14)
        Label { id: tagLabel; anchors.centerIn: parent; text: parent.text; color: parent.tone; font.pixelSize: Theme.s(10.5); font.weight: Font.Medium }
    }
    component GroupTitle: Label {
        topPadding: Theme.s(6)
        font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; font.letterSpacing: Theme.s(0.8); font.capitalization: Font.AllUppercase
        color: Theme.textDim
    }

    DiskHealthSection {}
    GroupTitle { text: "Cleanup" }

    // ---- disco y botón ----
    Rectangle {
        visible: !Cleanup.running
        width: parent.width
        implicitHeight: Theme.s(72)
        radius: Theme.radiusCard
        color: Theme.layer1
        border.width: 1; border.color: Theme.line
        readonly property var d: Cleanup.disk
        Column {
            id: freeCol
            anchors { left: parent.left; leftMargin: Theme.s(16); verticalCenter: parent.verticalCenter }
            Label { text: parent.parent.d ? `${Cleanup.size(parent.parent.d.free)} free` : "…"; color: Theme.textHi; font.pixelSize: Theme.s(24); font.weight: Font.DemiBold }
            Label { visible: !!parent.parent.d; color: Theme.textDim; font.pixelSize: Theme.s(11)
                text: parent.parent.d ? `of ${Cleanup.size(parent.parent.d.size)} · system disk` + (parent.parent.d.devices > 1 ? ` (${parent.parent.d.devices} drives)` : "") : "" }
        }
        Item {
            anchors { left: freeCol.right; leftMargin: Theme.s(24); right: cleanBtn.left; rightMargin: Theme.s(18); verticalCenter: parent.verticalCenter }
            height: Theme.s(30)
            readonly property var d: parent.d
            Label { anchors.left: parent.left; text: parent.d ? `${Cleanup.size(parent.d.used)} used` : ""; color: Theme.textDim; font.pixelSize: Theme.s(11) }
            Label { anchors.right: parent.right; font.pixelSize: Theme.s(11)
                text: Cleanup.measuring ? "Measuring…" : `≈ ${Cleanup.size(Cleanup.safeTotal)} can go safely`; color: Cleanup.measuring ? Theme.textDim : Theme.ok }
            Rectangle {
                id: bar
                anchors.bottom: parent.bottom
                width: parent.width; height: Theme.s(7); radius: height / 2
                color: Theme.layer3
                readonly property real used: parent.d ? parent.d.used / parent.d.size : 0
                readonly property real safe: parent.d ? Math.min(used, Cleanup.safeTotal / parent.d.size) : 0
                Rectangle { width: bar.width * (bar.used - bar.safe); height: parent.height; radius: height / 2; color: Theme.primary }
                Rectangle { x: bar.width * (bar.used - bar.safe); width: bar.width * bar.safe; height: parent.height; color: Theme.warn }
            }
        }
        ActionButton {
            id: cleanBtn
            anchors { right: parent.right; rightMargin: Theme.s(16); verticalCenter: parent.verticalCenter }
            implicitHeight: Theme.s(34)
            primary: true
            icon: "cleaning_services"
            text: page.chosenTotal > 0 ? `Clean ${Cleanup.size(page.chosenTotal)}…` : "Clean…"
            enabled: page.chosen.length > 0 && !Cleanup.measuring
            onClicked: { Cleanup.resetAuth(); confirm.open = true; if (page.needsPassword) cleanPass.input.forceActiveFocus(); }
        }
    }

    // ---- limpiando: pasos como el update de paquetes ----
    Rectangle {
        id: progress
        visible: Cleanup.running
        width: parent.width
        implicitHeight: progressCol.implicitHeight + Theme.s(32)
        radius: Theme.radiusCard
        color: Theme.layer2
        border.width: 1; border.color: Theme.line
        readonly property var steps: Cleanup.run?.state === "running" ? (Cleanup.run.steps ?? []) : []
        readonly property int step: Cleanup.run?.step ?? 0
        Column {
            id: progressCol
            x: Theme.s(16); y: Theme.s(16)
            width: parent.width - Theme.s(32)
            spacing: Theme.s(12)
            Row {
                spacing: Theme.s(12)
                Spinner { running: progress.visible; size: Theme.s(26); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: Cleanup.run?.auto ? "Cleaning automatically…" : "Cleaning…"; color: Theme.textHi; font.pixelSize: Theme.s(15); font.weight: Font.Medium }
                    Label { color: Theme.textDim
                        text: progress.steps.length > 0 ? `Step ${Math.min(progress.step + 1, progress.steps.length)} of ${progress.steps.length}`
                            + (Cleanup.rootIds.includes(progress.steps[progress.step]) ? " · the system items ask for your password" : "") : "Starting…" }
                }
            }
            ProgressBar { width: parent.width; indeterminate: progress.steps.length === 0
                value: progress.steps.length > 0 ? (progress.step + 0.5) / progress.steps.length : 0 }
            StepList { visible: progress.steps.length > 0; width: parent.width
                steps: progress.steps.map(s => ({ label: page.labels[s] ?? s })); current: progress.step }
        }
    }

    // ---- lo que se puede borrar, por grupo ----
    Repeater {
        model: page.groups
        delegate: Column {
            id: grp
            required property var modelData
            readonly property var ids: Cleanup.present.filter(id => Cleanup.group(id) === modelData.key)
            visible: ids.length > 0
            width: parent.width
            spacing: Theme.s(6)
            GroupTitle { text: grp.modelData.title }
            Repeater {
                model: grp.ids
                delegate: Rectangle {
                    id: card
                    required property string modelData
                    readonly property string id: modelData
                    readonly property bool empty: (page.items[id]?.size ?? 0) <= 0
                    readonly property var tag: page.tags[Cleanup.group(id)]
                    width: grp.width
                    implicitHeight: cardCol.implicitHeight + Theme.s(20)
                    radius: Theme.radiusCard
                    color: hover.hovered && !empty && !Cleanup.running ? Theme.layer2 : Theme.layer1
                    border.width: 1; border.color: Theme.line
                    opacity: empty ? 0.55 : 1
                    HoverHandler { id: hover }
                    // Debajo de todo: los clics en la lista de huérfanos no marcan/desmarcan la tarjeta
                    MouseArea { anchors.fill: parent; enabled: !card.empty && !Cleanup.running; cursorShape: Qt.PointingHandCursor; onClicked: page.toggle(card.id) }

                    CheckMark { id: check; x: Theme.s(14); y: Theme.s(10) + Theme.s(9); checked: page.isChecked(card.id) }
                    Rectangle {
                        id: iconBox
                        x: Theme.s(44); y: Theme.s(10) + Theme.s(2)
                        width: Theme.s(32); height: width; radius: Theme.s(8)
                        color: Theme.layer3
                        Icon { anchors.centerIn: parent; text: page.icons[card.id]; size: Theme.s(18); color: Theme.textDim }
                    }
                    Column {
                        id: cardCol
                        x: Theme.s(88); y: Theme.s(10)
                        width: parent.width - x - sizeLabel.width - Theme.s(30)
                        spacing: Theme.s(2)
                        Row {
                            spacing: Theme.s(8)
                            Label { text: page.labels[card.id]; color: Theme.textHi; font.pixelSize: Theme.s(13.5); anchors.verticalCenter: parent.verticalCenter }
                            Tag { text: card.tag[0]; tone: card.tag[1]; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Label {
                            width: parent.width
                            wrapMode: Text.WordWrap; elide: Text.ElideNone
                            text: page.describe(card.id); color: Theme.textDim; font.pixelSize: Theme.s(11.5)
                        }
                        // Huérfanos: la lista, para desmarcar los que se quieran conservar
                        Label {
                            visible: card.id === "orphans" && page.orphanPackages.length > 0
                            text: page.showOrphans ? "Hide the list" : "See the list"
                            color: Theme.primary; font.pixelSize: Theme.s(11.5)
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.showOrphans = !page.showOrphans }
                        }
                        Flow {
                            visible: card.id === "orphans" && page.showOrphans
                            opacity: check.checked ? 1 : 0.6
                            width: parent.width
                            topPadding: Theme.s(6)
                            spacing: Theme.s(6)
                            Repeater {
                                model: page.orphanPackages
                                delegate: Rectangle {
                                    id: pkg
                                    required property var modelData
                                    readonly property bool kept: page.keepOrphans.includes(modelData.name)
                                    width: pkgRow.implicitWidth + Theme.s(16); height: Theme.s(26); radius: Theme.s(6)
                                    color: Theme.layer2; border.width: 1; border.color: Theme.line
                                    Row {
                                        id: pkgRow
                                        anchors.centerIn: parent; spacing: Theme.s(6)
                                        CheckMark { checked: !pkg.kept; scale: 0.85; anchors.verticalCenter: parent.verticalCenter }
                                        Label { text: pkg.modelData.name; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); anchors.verticalCenter: parent.verticalCenter }
                                        Label { text: Cleanup.size(pkg.modelData.size); color: Theme.textDim; font.pixelSize: Theme.s(11); anchors.verticalCenter: parent.verticalCenter }
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: page.keepOrphans = pkg.kept ? page.keepOrphans.filter(n => n !== pkg.modelData.name) : [...page.keepOrphans, pkg.modelData.name]
                                    }
                                }
                            }
                        }
                    }
                    Label {
                        id: sizeLabel
                        anchors { right: parent.right; rightMargin: Theme.s(16); top: parent.top; topMargin: Theme.s(10) + Theme.s(8) }
                        text: card.id === "orphans" ? `${page.items.orphans?.count ?? 0} pkgs`
                            : (["pkgcache", "journal"].includes(card.id) && !card.empty ? "~" : "") + Cleanup.size(page.items[card.id]?.size)
                        color: Theme.textHi; font.pixelSize: Theme.s(13); font.weight: Font.DemiBold
                    }
                }
            }
        }
    }
    Label {
        visible: Cleanup.present.length === 0
        text: Cleanup.measuring ? "Measuring…" : "Nothing measured yet"
        color: Theme.textDim
    }

    // ---- mantenerlo limpio ----
    GroupTitle { text: "Keep it clean" }
    Section {
        SettingRow { divider: false; label: "Remind me"; description: "A notification when 20 GB or more can go, or when the disk is under 15% free"
            Switch { checked: Config.options.cleanup.remind; onToggled: Config.options.cleanup.remind = !Config.options.cleanup.remind } }
        SettingRow { label: "Clean automatically"
            description: "Only the Safe items that don't ask for a password, at login if it's due. You get a notification with what it freed"
            Segmented { options: [{ value: "off", label: "Off" }, { value: "weekly", label: "Weekly" }, { value: "monthly", label: "Monthly" }]
                value: Config.options.cleanup.auto; onPicked: v => Config.options.cleanup.auto = v } }
        SettingRow { label: "Trim the package cache after every update"
            description: "So it never grows again (keeps 2 versions). A pacman hook: adding or removing it asks for your password"
            Switch { checked: Cleanup.hookInstalled !== page.hookAsking; enabled: !Cleanup.hookBusy
                onToggled: { page.hookAsking = !page.hookAsking; Cleanup.hookError = ""; if (page.hookAsking) hookPass.input.forceActiveFocus(); } } }
        // Contraseña para el hook, en la misma página (como Update)
        Row {
            visible: page.hookAsking
            leftPadding: Theme.s(0); bottomPadding: Theme.s(10)
            spacing: Theme.s(6)
            TextBox {
                id: hookPass
                width: Theme.s(280)
                placeholder: "Password for sudo"
                input.echoMode: TextInput.Password
                enabled: !Cleanup.hookBusy
                error: Cleanup.hookError !== ""
                onAccepted: page.submitHook()
                input.Keys.onEscapePressed: page.hookAsking = false
            }
            ActionButton { text: "Cancel"; onClicked: page.hookAsking = false }
            ActionButton { primary: true; text: Cleanup.hookBusy ? "Checking…" : Cleanup.hookInstalled ? "Remove hook" : "Add hook"
                enabled: !Cleanup.hookBusy; onClicked: page.submitHook() }
            Label { visible: Cleanup.hookError !== ""; text: Cleanup.hookError; color: Theme.error; anchors.verticalCenter: parent.verticalCenter }
        }
        SettingRow {
            label: "Last cleaned"
            description: {
                const d = Cleanup.data;
                if (!d?.lastCleaned) return Cleanup.run?.state === "error" ? Cleanup.run.message : "Never";
                const when = new Date(d.lastCleaned).toLocaleString(Qt.locale(), Locale.ShortFormat);
                return `${when} · ${Cleanup.run?.message ?? ""}`;
            }
            Row {
                spacing: Theme.s(8)
                ActionButton { visible: !!Cleanup.run?.log && !Cleanup.running; icon: "description"; text: "Open log"; onClicked: Cleanup.openLog() }
                ActionButton { icon: "refresh"; text: Cleanup.measuring ? "Measuring…" : "Measure again"; spinning: Cleanup.measuring
                    enabled: !Cleanup.measuring && !Cleanup.running; onClicked: Cleanup.measure() }
            }
        }
    }

    // ---- confirmación con la lista exacta ----
    Modal {
        id: confirm
        title: `Clean ${Cleanup.size(page.chosenTotal)}?`
        subtitle: "This is exactly what will be deleted. Nothing else is touched."
        cardWidth: Theme.s(620)
        Rectangle {
            width: parent.width
            implicitHeight: table.implicitHeight + Theme.s(20)
            radius: Theme.radiusCard
            color: Theme.layer2
            Column {
                id: table
                x: Theme.s(12); y: Theme.s(10)
                width: parent.width - Theme.s(24)
                spacing: Theme.s(4)
                Repeater {
                    model: page.chosen
                    delegate: Item {
                        required property string modelData
                        width: table.width; height: whatLabel.implicitHeight
                        Label { width: Theme.s(150); text: page.shortLabels[parent.modelData]; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); elide: Text.ElideRight }
                        Label { id: whatLabel; x: Theme.s(158); width: parent.width - x - Theme.s(80); text: page.what(parent.modelData)
                            wrapMode: Text.WordWrap; elide: Text.ElideNone; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
                        Label { anchors.right: parent.right; text: Cleanup.size(page.sizeOf(parent.modelData)); font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5) }
                    }
                }
            }
        }
        // Contraseña de sudo solo si hay algo del sistema (como Update): se valida antes de lanzar
        Column {
            visible: page.needsPassword
            width: parent.width; topPadding: Theme.s(12)
            spacing: Theme.s(6)
            Label {
                width: parent.width
                wrapMode: Text.WordWrap; elide: Text.ElideNone
                text: "Package cache, logs, crash dumps and packages are system files: they need your password."
                color: Theme.textDim; font.pixelSize: Theme.s(11.5)
            }
            TextBox {
                id: cleanPass
                width: Theme.s(320)
                placeholder: "Password for sudo"
                input.echoMode: TextInput.Password
                enabled: Cleanup.authState !== "checking"
                error: Cleanup.authState === "wrong" || Cleanup.authState === "failed"
                onAccepted: page.submitClean()
            }
            Label {
                visible: Cleanup.authState === "wrong" || Cleanup.authState === "failed"
                text: Cleanup.authState === "wrong" ? "Wrong password" : "Couldn't check the password"
                color: Theme.error
            }
        }
        Label {
            visible: page.chosen.includes("browsers") && (page.items.browsers?.running ?? []).length > 0
            width: parent.width; topPadding: Theme.s(6)
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            text: `Close ${page.browserNames(page.items.browsers?.running ?? [])} first: browser caches are skipped while it's open.`
            color: Theme.warn; font.pixelSize: Theme.s(11.5)
        }
        Row {
            anchors.right: parent.right
            topPadding: Theme.s(14)
            spacing: Theme.s(8)
            ActionButton { text: "Cancel"; onClicked: confirm.close() }
            ActionButton { primary: true; text: Cleanup.authState === "checking" ? "Checking…" : "Clean"
                enabled: Cleanup.authState !== "checking"; onClicked: page.submitClean() }
        }
    }
}
