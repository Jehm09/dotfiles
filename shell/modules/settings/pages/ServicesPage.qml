import QtQuick
import Quickshell
import Quickshell.Io
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

Page {
    id: page
    title: "Services"
    description: "Things the shell looks up online."
    readonly property var w: Config.options.weather
    readonly property var t: Config.options.translate

    Section {
        icon: "partly_cloudy_day"; title: "Weather"; subtitle: Weather.ready ? `${Weather.temperature}°C · ${Weather.description}` : ""
        SettingRow { divider: false; label: "City"; description: "Open-Meteo, no account needed"
            Rectangle {
                width: Theme.s(220); height: Theme.s(30); radius: Theme.radiusControl
                color: Theme.layer2; border.width: 1; border.color: city.activeFocus ? Theme.primary : Theme.line
                TextInput {
                    id: city
                    anchors { fill: parent; leftMargin: Theme.s(8); rightMargin: Theme.s(8) }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.s(12); clip: true
                    text: page.w.city
                    onEditingFinished: page.w.city = text.trim()
                }
            }
        }
        SettingRow { label: "Refresh every"
            ValueSlider { value: page.w.refreshMinutes; from: 5; to: 120; stepSize: 5; suffix: " min"; onMoved: v => page.w.refreshMinutes = v } }
    }

    // Explain: lo que se guarda vive en el script (explain-region.py --stats / --clear)
    readonly property string script: Paths.scripts + "/images/explain-region.py"
    property var stats: ({ entries: 0, bytes: 0, oldest: 0 })
    Process {
        id: statsProc
        running: true
        command: ["python3", "-B", page.script, "--stats"]
        stdout: StdioCollector { onStreamFinished: { try { page.stats = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: clearProc
        command: ["python3", "-B", page.script, "--clear"]
        onExited: statsProc.running = true
    }
    Component.onCompleted: ClaudeAccounts.refresh()
    // Segmented del traductor: se guarda el alias, o el email si no tiene
    readonly property var accountOptions: ClaudeAccounts.accounts.map(a => ({ value: a.alias || a.email, label: ClaudeAccounts.label(a) }))
    property bool confirmClear: false
    Timer { id: confirmTimeout; interval: 5000; onTriggered: page.confirmClear = false }
    function size(b) { return b < 1024 ? `${b} B` : b < 1048576 ? `${Math.round(b / 1024)} KB` : `${(b / 1048576).toFixed(1)} MB`; }

    Section {
        icon: "translate"; title: "Translate"; subtitle: "Super+Shift+E · English text in a region, explained in Spanish"
        SettingRow { divider: false; label: "Model"
            description: "Haiku answers in about 5 s. Sonnet and Opus explain better but take longer and use more of your Claude plan"
            Segmented {
                value: page.t.model
                options: [{ value: "haiku", label: "Haiku" }, { value: "sonnet", label: "Sonnet" }, { value: "opus", label: "Opus" }]
                onPicked: v => page.t.model = v
            }
        }
        SettingRow { label: "Account"; visible: page.accountOptions.length > 0
            description: "Claude account it uses (claude-swap). Active = whichever is logged in right now"
            Segmented {
                value: page.t.account
                options: [{ value: "", label: "Active" }, ...page.accountOptions]
                onPicked: v => page.t.account = v
            }
        }
        SettingRow { label: "Keep answers"
            description: "Translating the same text again reuses the saved answer, without asking Claude. Older ones are removed on the next translation"
            Segmented {
                value: page.t.keepDays
                options: [{ value: 7, label: "7 days" }, { value: 30, label: "30 days" }, { value: 90, label: "90 days" }, { value: 0, label: "Forever" }]
                onPicked: v => page.t.keepDays = v
            }
        }
        SettingRow { label: "Saved answers"
            description: page.stats.entries === 0 ? "Nothing saved yet"
                : `${page.stats.entries} ${page.stats.entries === 1 ? "answer" : "answers"} · ${page.size(page.stats.bytes)}`
                    + (page.stats.oldest ? ` · oldest from ${new Date(page.stats.oldest * 1000).toLocaleDateString(Qt.locale(), "d MMM")}` : "")
            ActionButton {
                enabled: page.stats.entries > 0 && !clearProc.running
                icon: "delete"; text: page.confirmClear ? "Clear all?" : "Clear"; primary: page.confirmClear
                onClicked: {
                    if (!page.confirmClear) { page.confirmClear = true; confirmTimeout.restart(); return; }
                    page.confirmClear = false;
                    clearProc.running = true;
                }
            }
        }
    }

    // ---------- Cuentas de Claude (claude-swap) ----------
    readonly property color yellow: Qt.hsla(0.14, 0.75, Theme.error.hslLightness, 1)
    Section {
        icon: "account_circle"; title: "Claude accounts"
        subtitle: "claude-swap · cswap switch changes the one Claude Code uses"
        actions: ActionButton { icon: "refresh"; spinning: ClaudeAccounts.busy; onClicked: ClaudeAccounts.refresh() }

        SettingRow { divider: false; visible: ClaudeAccounts.loaded && !ClaudeAccounts.installed
            label: "claude-swap is not installed"; description: "Install it with: uv tool install claude-swap (or the claude-swap AUR package)" }

        // Como `cswap list`: encabezado (número, alias, email, ACTIVE, plan) y una barra por ventana de uso
        Repeater {
            model: ClaudeAccounts.accounts
            delegate: Column {
                id: acct
                required property var modelData
                required property int index
                width: parent.width
                spacing: Theme.s(6)
                bottomPadding: Theme.s(12)
                topPadding: Theme.s(12)
                Rectangle { visible: acct.index > 0; width: parent.width; height: 1; color: Theme.line }
                Item {
                  width: parent.width; height: Math.max(header.implicitHeight, useBtn.implicitHeight)
                  // Activar: pasa a ser la cuenta de Claude Code (terminal, Zed…)
                  ActionButton {
                    id: useBtn
                    visible: !acct.modelData.active
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    icon: "swap_horiz"; text: ClaudeAccounts.switching === acct.modelData.email ? "Switching…" : "Use"
                    spinning: ClaudeAccounts.switching === acct.modelData.email
                    enabled: ClaudeAccounts.switching === ""
                    onClicked: ClaudeAccounts.activate(acct.modelData)
                  }
                  Row {
                    id: header
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.s(10)
                    Label { text: acct.modelData.number; color: Theme.textDim; font.family: Theme.fontMono; anchors.verticalCenter: parent.verticalCenter }
                    // El alias: clic para cambiarlo (vacío = sin alias)
                    Item {
                        width: editing ? aliasBox.width : aliasLabel.implicitWidth; height: Theme.s(26)
                        anchors.verticalCenter: parent.verticalCenter
                        property bool editing: false
                        Label {
                            id: aliasLabel
                            visible: !parent.editing
                            anchors.verticalCenter: parent.verticalCenter
                            text: acct.modelData.alias || "set alias"
                            color: acct.modelData.alias ? Theme.primary : Theme.textDim
                            font.family: Theme.fontMono; font.weight: Font.Bold; font.italic: !acct.modelData.alias
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { parent.parent.editing = true; aliasBox.text = acct.modelData.alias ?? ""; aliasBox.input.forceActiveFocus(); aliasBox.input.selectAll(); } }
                        }
                        TextBox {
                            id: aliasBox
                            visible: parent.editing
                            width: Theme.s(140); height: Theme.s(26)
                            anchors.verticalCenter: parent.verticalCenter
                            placeholder: "Alias"
                            onAccepted: input.focus = false
                            onEditingFinished: { parent.editing = false; ClaudeAccounts.setAlias(acct.modelData, text); }
                        }
                    }
                    Label { text: acct.modelData.email; color: Theme.textDim; font.family: Theme.fontMono; anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        visible: acct.modelData.active
                        anchors.verticalCenter: parent.verticalCenter
                        width: activeText.implicitWidth + Theme.s(14); height: Theme.s(20); radius: Theme.s(4)
                        color: Theme.primary
                        Label { id: activeText; anchors.centerIn: parent; text: "ACTIVE"; color: Theme.textOnPrimary; font.family: Theme.fontMono; font.pixelSize: Theme.s(11); font.weight: Font.Bold }
                    }
                    Label { visible: !!acct.modelData.plan?.label; text: "· " + (acct.modelData.plan?.label ?? ""); color: Theme.secondary; font.family: Theme.fontMono; anchors.verticalCenter: parent.verticalCenter }
                    Label { visible: !!acct.modelData.usageStatus && acct.modelData.usageStatus !== "ok"; text: "· needs sign-in again"; color: Theme.error; font.family: Theme.fontMono; anchors.verticalCenter: parent.verticalCenter }
                  }
                }
                Repeater {
                    model: [["5h", acct.modelData.usage?.fiveHour, "├"], ["7d", acct.modelData.usage?.sevenDay, "└"]].filter(w => w[1])
                    delegate: Row {
                        id: win
                        required property var modelData
                        readonly property var w: modelData[1]
                        // Como una batería al revés: verde con poco uso, amarillo a la mitad, rojo cerca del límite
                        readonly property color tone: w.pct >= 80 ? Theme.error : w.pct >= 50 ? page.yellow : Theme.ok
                        spacing: Theme.s(10)
                        leftPadding: Theme.s(14)
                        Label { text: win.modelData[2] + " " + win.modelData[0] + ":"; color: Theme.textDim; font.family: Theme.fontMono; width: Theme.s(52); anchors.verticalCenter: parent.verticalCenter }
                        Item {
                            width: Theme.s(185); height: Theme.s(14)
                            anchors.verticalCenter: parent.verticalCenter
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: Theme.s(4); radius: height / 2; color: Theme.layer3 }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(height, parent.width * Math.min(1, win.w.pct / 100)); height: Theme.s(4); radius: height / 2
                                color: win.tone
                            }
                            // Umbral en el que cswap auto cambia de cuenta
                            Rectangle { x: parent.width * ClaudeAccounts.threshold / 100; width: Theme.s(2); height: parent.height; radius: 1; color: Theme.textDim }
                        }
                        Label { text: Math.round(win.w.pct) + "%"; color: win.tone; font.family: Theme.fontMono; width: Theme.s(44); horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter }
                        Label { text: "resets " + (win.w.clock ?? ""); color: Theme.textDim; font.family: Theme.fontMono; width: Theme.s(168); anchors.verticalCenter: parent.verticalCenter }
                        Label { text: win.w.countdown ? "in " + win.w.countdown : ""; color: Theme.textDim; font.family: Theme.fontMono; width: Theme.s(84); anchors.verticalCenter: parent.verticalCenter }
                        Label { visible: !!win.w.aheadOfPace; text: "(ahead of pace)"; color: Theme.warn; font.family: Theme.fontMono; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
        }
        Label { visible: ClaudeAccounts.switchError !== ""; width: parent.width; bottomPadding: Theme.s(8)
            text: ClaudeAccounts.switchError; color: Theme.error; font.pixelSize: Theme.s(12); wrapMode: Text.WordWrap }
        Label { visible: ClaudeAccounts.aliasError !== ""; width: parent.width; bottomPadding: Theme.s(8)
            text: ClaudeAccounts.aliasError; color: Theme.error; font.pixelSize: Theme.s(12); wrapMode: Text.WordWrap }

        // Agregar: alias opcional y el link para abrir en el navegador donde está esa cuenta
        SettingRow {
            visible: ClaudeAccounts.installed && (ClaudeAccounts.loginState === "" || ClaudeAccounts.loginState === "starting")
            divider: ClaudeAccounts.accounts.length > 0
            icon: "login"; label: "Add account"
            description: "Gives you a sign-in link. Open it in the browser where that account is logged in (or a private window) and paste back the code it shows"
            Row {
                spacing: Theme.s(8)
                TextBox { id: newAlias; width: Theme.s(150); placeholder: "Alias (optional)"; anchors.verticalCenter: parent.verticalCenter
                    onAccepted: ClaudeAccounts.startLogin(text) }
                ActionButton { icon: "link"; text: ClaudeAccounts.loginState === "starting" ? "Getting link…" : "Get link"
                    spinning: ClaudeAccounts.loginState === "starting"; primary: true; anchors.verticalCenter: parent.verticalCenter
                    enabled: ClaudeAccounts.loginState === ""
                    onClicked: ClaudeAccounts.startLogin(newAlias.text) }
            }
        }
        Column {
            visible: ClaudeAccounts.loginState === "link" || ClaudeAccounts.loginState === "verifying"
            width: parent.width
            topPadding: Theme.s(12); bottomPadding: Theme.s(12)
            spacing: Theme.s(10)
            Rectangle { width: parent.width; height: 1; color: Theme.line; visible: ClaudeAccounts.accounts.length > 0 }
            Label { text: "1 · Open this link where the account is logged in"; color: Theme.text; font.weight: Font.Medium }
            Row {
                width: parent.width
                spacing: Theme.s(8)
                Rectangle {
                    width: parent.width - copyBtn.width - parent.spacing; height: Theme.s(32)
                    radius: Theme.radiusControl; color: Theme.layer2; border.width: 1; border.color: Theme.line
                    Label { anchors { fill: parent; leftMargin: Theme.s(10); rightMargin: Theme.s(10) }
                        verticalAlignment: Text.AlignVCenter; elide: Text.ElideMiddle
                        text: ClaudeAccounts.loginLink; color: Theme.textDim; font.family: Theme.fontMono; font.pixelSize: Theme.s(11.5) }
                }
                ActionButton { id: copyBtn; icon: copied.running ? "check" : "content_copy"; text: copied.running ? "Copied" : "Copy"
                    onClicked: { ClaudeAccounts.copyLink(); copied.restart(); }
                    Timer { id: copied; interval: 2000 } }
            }
            Label { text: "2 · Paste the code the page shows"; color: Theme.text; font.weight: Font.Medium }
            Row {
                spacing: Theme.s(8)
                TextBox { id: code; width: Theme.s(320); placeholder: "Code"; enabled: ClaudeAccounts.loginState === "link"
                    onAccepted: ClaudeAccounts.sendCode(text) }
                ActionButton { icon: "check"; text: ClaudeAccounts.loginState === "verifying" ? "Adding…" : "Add"; primary: true
                    spinning: ClaudeAccounts.loginState === "verifying"; enabled: ClaudeAccounts.loginState === "link" && code.text.trim() !== ""
                    onClicked: ClaudeAccounts.sendCode(code.text) }
                ActionButton { icon: "close"; text: "Cancel"; onClicked: { code.text = ""; ClaudeAccounts.cancelLogin(); } }
            }
        }
        Item {
            visible: ClaudeAccounts.loginState === "done" || ClaudeAccounts.loginState === "error"
            width: parent.width; height: result.implicitHeight + Theme.s(20)
            Notice {
                id: result
                y: Theme.s(10)
                icon: ClaudeAccounts.loginState === "done" ? "check_circle" : "error"
                tone: ClaudeAccounts.loginState === "done" ? Theme.primary : Theme.error
                text: ClaudeAccounts.loginMessage
                action: ClaudeAccounts.loginState === "done" ? "OK" : "Close"
                onActed: { code.text = ""; newAlias.text = ""; ClaudeAccounts.cancelLogin(); }
            }
        }
    }
}
