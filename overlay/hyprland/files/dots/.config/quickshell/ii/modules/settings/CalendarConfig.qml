pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * Calendarios de las cuentas de Evolution y festivos. Las cuentas (Gmail, Outlook/Hotmail...) se agregan
 * en Evolution, que hace el login y sincroniza (evolution-data-server); scripts/calendar/calendar_sync.py
 * lee esos eventos. Acá cada calendario se puede ocultar o cambiar de color (solo en el shell).
 */
ContentPage {
    id: page
    forceWidth: true

    // "cuenta|calendario" con la paleta abierta; sobrevive a que accounts.json se recargue.
    property string editingColor: ""

    // Paleta de Google Calendar.
    readonly property var palette: [
        "#d50000", "#e67c73", "#f4511e", "#f6bf26", "#33b679", "#0b8043",
        "#039be5", "#3f51b5", "#7986cb", "#8e24aa", "#ad1457", "#616161"
    ]
    readonly property var providerIcons: ({
        google: "mail", microsoft365: "window", ews: "window", webdav: "cloud", local: "computer", contacts: "contacts"
    })

    function runScript(args) {
        CalendarEvents.run(args);
    }

    function relativeTime(ms) {
        DateTime.time; // se refresca con el reloj
        if (!ms) return Translation.tr("never");
        const minutes = Math.floor((Date.now() - ms) / 60000);
        if (minutes < 1) return Translation.tr("just now");
        if (minutes < 60) return Translation.tr("%1 min ago").arg(minutes);
        const hours = Math.floor(minutes / 60);
        if (hours < 24) return Translation.tr("%1 h ago").arg(hours);
        return new Date(ms).toLocaleString(Qt.locale(Config.options.calendar.locale), "d MMM hh:mm");
    }

    // Al abrir la página se relee Evolution (local, rápido): muestra cuentas recién agregadas allá.
    Component.onCompleted: CalendarEvents.sync()

    // --- Cuentas ---------------------------------------------------------------------------------------

    ContentSection {
        icon: "event"
        title: Translation.tr("Calendar accounts")

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: Translation.tr("Accounts come from Evolution: add or remove them there (Edit → Accounts → Add → Collection Account). Hotmail/Outlook needs the evolution-ews package. Events show up in the sidebar calendar, the bar clock popup and the calendar window. Read-only.")
        }

        Repeater {
            model: CalendarEvents.accounts
            delegate: AccountCard {}
        }

        StyledText {
            visible: CalendarEvents.accounts.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 6
            horizontalAlignment: Text.AlignHCenter
            color: Appearance.colors.colSubtext
            text: Translation.tr("No calendars found. Add an account in Evolution.")
        }

        RowLayout {
            Layout.topMargin: 6
            spacing: 8
            RippleButtonWithIcon {
                materialIcon: "manage_accounts"
                mainText: Translation.tr("Open Evolution")
                colBackground: Appearance.colors.colSecondaryContainer
                colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                onClicked: Quickshell.execDetached(["evolution", "-c", "calendar"])
                StyledToolTip {
                    text: Translation.tr("Add accounts in Edit → Accounts, then come back and press Sync now")
                }
            }
            Item { Layout.fillWidth: true }
            RippleButtonWithIcon {
                enabled: !CalendarEvents.syncing
                materialIcon: "sync"
                spinning: CalendarEvents.syncing
                mainText: CalendarEvents.syncing ? Translation.tr("Syncing…") : Translation.tr("Sync now")
                onClicked: CalendarEvents.sync(true)
            }
        }
    }

    // --- Sincronización y avisos -----------------------------------------------------------------------

    ContentSection {
        icon: "notifications_active"
        title: Translation.tr("Sync and reminders")

        ConfigSpinBox {
            icon: "sync"
            text: Translation.tr("Sync every (minutes)")
            value: Config.options.calendar.events.syncMinutes
            from: 5
            to: 120
            stepSize: 5
            onValueChanged: Config.options.calendar.events.syncMinutes = value
        }
        ConfigSwitch {
            buttonIcon: "notifications"
            text: Translation.tr("Notify before events")
            checked: Config.options.calendar.events.notify
            onCheckedChanged: Config.options.calendar.events.notify = checked
        }
        ConfigSpinBox {
            enabled: Config.options.calendar.events.notify
            icon: "alarm"
            text: Translation.tr("Minutes before")
            value: Config.options.calendar.events.notifyMinutes
            from: 0
            to: 120
            stepSize: 5
            onValueChanged: Config.options.calendar.events.notifyMinutes = value
        }
    }

    // --- Festivos ----------------------------------------------------------------------------------------

    ContentSection {
        id: calendarSection
        icon: "event_busy"
        title: Translation.tr("Holidays")

        readonly property string storedApiKey: KeyringStorage.keyringData?.holidays?.apiKey ?? ""
        Component.onCompleted: KeyringStorage.fetchKeyringData()

        // El shell principal es otro proceso: se le avisa por IPC para que vuelva a pedir los festivos
        Timer {
            id: holidaysRefreshDebounce
            interval: 1000
            onTriggered: QsLaunch.detached(["-p", Quickshell.shellPath(""), "ipc", "call", "holidays", "refresh"])
        }
        Timer {
            id: apiKeySaveDebounce
            interval: 1000
            onTriggered: {
                if (apiKeyField.text === calendarSection.storedApiKey) return;
                KeyringStorage.setNestedField(["holidays", "apiKey"], apiKeyField.text.trim());
                holidaysRefreshDebounce.restart();
            }
        }

        ConfigSwitch {
            buttonIcon: "event_busy"
            text: Translation.tr("Show holidays (festivos.com.co)")
            checked: Config.options.calendar.holidays.enable
            onCheckedChanged: {
                Config.options.calendar.holidays.enable = checked;
            }
        }
        ConfigSpinBox {
            icon: "av_timer"
            text: Translation.tr("Polling interval (days)")
            value: Config.options.calendar.holidays.fetchIntervalDays
            from: 1
            to: 30
            stepSize: 1
            onValueChanged: {
                Config.options.calendar.holidays.fetchIntervalDays = value;
            }
        }
        MaterialTextArea {
            Layout.fillWidth: true
            placeholderText: Translation.tr("API URL (empty = %1)").arg(Holidays.defaultApiUrl)
            text: Config.options.calendar.holidays.apiUrl
            wrapMode: TextEdit.Wrap
            onTextChanged: {
                if (text === Config.options.calendar.holidays.apiUrl) return;
                Config.options.calendar.holidays.apiUrl = text;
                holidaysRefreshDebounce.restart();
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            MaterialTextField {
                id: apiKeyField
                property bool revealed: false
                Layout.fillWidth: true
                // Se habilita recién con el keyring cargado: guardar antes pisaría el resto de sus datos
                enabled: KeyringStorage.loaded
                placeholderText: KeyringStorage.loaded ? Translation.tr("API key (stored in the keyring)") : Translation.tr("Loading keyring...")
                text: calendarSection.storedApiKey
                echoMode: revealed ? TextInput.Normal : TextInput.Password
                wrapMode: TextInput.NoWrap
                onTextChanged: {
                    if (text !== calendarSection.storedApiKey) apiKeySaveDebounce.restart();
                }
            }
            RippleButton {
                implicitWidth: 36
                implicitHeight: 36
                buttonRadius: Appearance.rounding.full
                onClicked: apiKeyField.revealed = !apiKeyField.revealed
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: apiKeyField.revealed ? "visibility_off" : "visibility"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledToolTip { text: apiKeyField.revealed ? Translation.tr("Hide") : Translation.tr("Show") }
            }
        }
    }

    // --- Componentes -------------------------------------------------------------------------------------

    component AccountCard: Rectangle {
        id: card
        required property var modelData
        readonly property var account: modelData
        readonly property bool hasError: account.status === "error"

        Layout.fillWidth: true
        Layout.topMargin: 6
        implicitHeight: cardColumn.implicitHeight + 24
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer2

        ColumnLayout {
            id: cardColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 12
            }
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    implicitWidth: 36
                    implicitHeight: 36
                    radius: 18
                    color: Appearance.colors.colSecondaryContainer
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: page.providerIcons[card.account.provider] ?? "event"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: card.account.email
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: card.hasError ? Appearance.colors.colError : Appearance.colors.colSubtext
                        text: card.hasError ? Translation.tr("Error: %1").arg(card.account.error)
                            : `${card.account.providerName ?? ""} · ${Translation.tr("synced %1").arg(page.relativeTime(card.account.lastSync))}`
                    }
                }
            }

            Repeater {
                model: card.account.calendars ?? []
                delegate: CalendarRow {
                    account: card.account
                }
            }
        }
    }

    component CalendarRow: ColumnLayout {
        id: row
        required property var modelData
        required property var account
        readonly property var calendar: modelData
        readonly property string key: `${account.id}|${calendar.id}`
        readonly property color shownColor: calendar.color || calendar.providerColor
        Layout.fillWidth: true
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 6
            spacing: 10
            RippleButton {
                implicitWidth: 24
                implicitHeight: 24
                buttonRadius: Appearance.rounding.full
                colBackground: row.shownColor
                colBackgroundHover: Qt.lighter(row.shownColor, 1.15)
                opacity: row.calendar.enabled ? 1 : 0.4
                onClicked: page.editingColor = page.editingColor === row.key ? "" : row.key
                StyledToolTip { text: Translation.tr("Change color") }
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: row.calendar.enabled ? Appearance.colors.colOnLayer2 : Appearance.colors.colSubtext
                text: row.calendar.primary ? `${row.calendar.name}  ·  ${Translation.tr("main")}` : row.calendar.name
            }
            StyledSwitch {
                checked: row.calendar.enabled
                onClicked: page.runScript(["set-calendar", row.account.id, row.calendar.id, "--enabled", checked ? "1" : "0"])
            }
        }

        // Paleta: un clic aplica el color; "auto" vuelve al color del proveedor.
        Flow {
            visible: page.editingColor === row.key
            Layout.fillWidth: true
            Layout.leftMargin: 40
            Layout.bottomMargin: 4
            spacing: 6
            Repeater {
                model: page.palette
                delegate: RippleButton {
                    required property string modelData
                    implicitWidth: 26
                    implicitHeight: 26
                    buttonRadius: Appearance.rounding.full
                    colBackground: modelData
                    colBackgroundHover: Qt.lighter(modelData, 1.15)
                    onClicked: {
                        page.runScript(["set-calendar", row.account.id, row.calendar.id, "--color", modelData]);
                        page.editingColor = "";
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: row.calendar.color.toLowerCase() === parent.modelData
                        text: "check"
                        iconSize: Appearance.font.pixelSize.normal
                        color: "white"
                    }
                }
            }
            RippleButtonWithIcon {
                implicitHeight: 26
                materialIcon: "restart_alt"
                mainText: Translation.tr("Provider color")
                onClicked: {
                    page.runScript(["set-calendar", row.account.id, row.calendar.id, "--color", ""]);
                    page.editingColor = "";
                }
            }
        }
    }
}
