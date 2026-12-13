import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * Bloqueo, pantalla de inicio (greetd) y huella. La pantalla de inicio puede ser sysc-greet o la misma del
 * bloqueo (greeter.qml); la elección y los monitores se copian sin sudo a /var/lib/greeter/shared
 * (services/GreeterSync.qml → scripts/greeter/sync-greeter.sh) y los lee el Lua del greeter al arrancar.
 */
ContentPage {
    id: page
    forceWidth: true

    // --- Instalación de la pantalla de inicio: la maneja GreeterSync (un solo pkexec en todo el shell) -------
    Component.onCompleted: GreeterSync.checkInstall()

    // Al elegir una opción: si falta instalar, aparece el cuadro de contraseña (dentro de la página).
    property bool askingPassword: false
    function applyLoginChange() {
        if (GreeterSync.installState === "ready") GreeterSync.syncSoon();
        else if (GreeterSync.installState !== "installing") page.askPassword();
    }
    function askPassword() {
        page.askingPassword = true;
        installPrompt.focusField();
    }
    Connections {
        target: GreeterSync
        function onInstallStateChanged() {
            if (GreeterSync.installState === "ready" && !GreeterSync.wrongPassword) page.askingPassword = false;
        }
    }

    // --- Huella (fprintd) ---------------------------------------------------------------------------------
    readonly property var fingerNames: ({
        "left-thumb": Translation.tr("Left thumb"), "left-index-finger": Translation.tr("Left index"),
        "left-middle-finger": Translation.tr("Left middle"), "left-ring-finger": Translation.tr("Left ring"),
        "left-little-finger": Translation.tr("Left little"), "right-thumb": Translation.tr("Right thumb"),
        "right-index-finger": Translation.tr("Right index"), "right-middle-finger": Translation.tr("Right middle"),
        "right-ring-finger": Translation.tr("Right ring"), "right-little-finger": Translation.tr("Right little")
    })
    property string fprintState: "checking" // checking | missing | noreader | ready
    property var enrolledFingers: []
    property string enrollingFinger: ""
    property int enrollPasses: 0
    property string enrollMessage: ""

    function refreshFingerprints() {
        fprintListProc.running = false;
        fprintListProc.running = true;
    }

    Process {
        id: fprintListProc
        running: true
        command: ["bash", "-c", "command -v fprintd-list >/dev/null || { echo '@missing'; exit 0; }; fprintd-list \"$USER\" 2>&1"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.includes("@missing")) page.fprintState = "missing";
                else if (/No devices available|no device/i.test(text)) page.fprintState = "noreader";
                else page.fprintState = "ready";
                page.enrolledFingers = [...text.matchAll(/#\d+:\s*(\S+)/g)].map(match => match[1]);
            }
        }
    }

    // fprintd-enroll informa cada toque: enroll-stage-passed, enroll-retry-scan, ..., enroll-completed/failed.
    Process {
        id: enrollProc
        command: ["fprintd-enroll", "-f", page.enrollingFinger]
        stdout: SplitParser {
            onRead: line => {
                const result = /Enroll result:\s*(\S+)/.exec(line)?.[1] ?? "";
                if (result === "enroll-stage-passed") {
                    page.enrollPasses += 1;
                    page.enrollMessage = Translation.tr("Good. Lift your finger and touch the sensor again");
                } else if (result === "enroll-completed") {
                    page.enrollMessage = Translation.tr("Fingerprint saved");
                } else if (result.startsWith("enroll-retry") || result === "enroll-swipe-too-short"
                        || result === "enroll-finger-not-centered" || result === "enroll-remove-and-retry") {
                    page.enrollMessage = Translation.tr("Didn't read well, try again (cover the whole sensor)");
                } else if (result === "enroll-duplicate") {
                    page.enrollMessage = Translation.tr("That finger is already saved");
                } else if (result.length > 0) {
                    page.enrollMessage = Translation.tr("Could not save it (%1)").arg(result);
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            page.enrollingFinger = "";
            page.refreshFingerprints();
        }
    }

    Process {
        id: deleteProc
        onExited: page.refreshFingerprints()
    }

    function enroll(finger) {
        page.enrollPasses = 0;
        page.enrollMessage = Translation.tr("Touch the sensor with your %1").arg(page.fingerNames[finger].toLowerCase());
        page.enrollingFinger = finger;
        enrollProc.running = true;
    }

    // ------------------------------------------------------------------------------------------------------
    ContentSection {
        icon: "lock"
        title: Translation.tr("Lock screen")

        ConfigSwitch {
            buttonIcon: "account_circle"
            text: Translation.tr('Lock right after logging in')
            checked: Config.options.lock.launchOnStartup
            onCheckedChanged: Config.options.lock.launchOnStartup = checked
        }
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            text: Translation.tr("Only for logging in without a login screen (autologin). With the login screen below you would type the password twice: leave it off")
        }

        ConfigSwitch {
            buttonIcon: "water_drop"
            text: Translation.tr('Use Hyprlock (instead of Quickshell)')
            checked: Config.options.lock.useHyprlock
            onCheckedChanged: Config.options.lock.useHyprlock = checked
            StyledToolTip {
                text: Translation.tr("Hyprlock does not share this design with the login screen")
            }
        }

        ContentSubsection {
            title: Translation.tr("Security")

            ConfigSwitch {
                buttonIcon: "settings_power"
                text: Translation.tr('Require password to power off/restart')
                checked: Config.options.lock.security.requirePasswordToPower
                onCheckedChanged: Config.options.lock.security.requirePasswordToPower = checked
                StyledToolTip {
                    text: Translation.tr("Remember that on most devices one can always hold the power button to force shutdown\nThis only makes it a tiny bit harder for accidents to happen")
                }
            }

            ConfigSwitch {
                buttonIcon: "key_vertical"
                text: Translation.tr('Also unlock keyring')
                checked: Config.options.lock.security.unlockKeyring
                onCheckedChanged: Config.options.lock.security.unlockKeyring = checked
                StyledToolTip {
                    text: Translation.tr("This is usually safe and needed for your browser and AI sidebar anyway\nMostly useful for those who use lock on startup instead of a display manager that does it (GDM, SDDM, etc.)")
                }
            }
        }

        ContentSubsection {
            title: Translation.tr("Style (also the login screen)")

            ConfigSwitch {
                buttonIcon: "center_focus_weak"
                text: Translation.tr('Center clock')
                checked: Config.options.lock.centerClock
                onCheckedChanged: Config.options.lock.centerClock = checked
            }

            ConfigSwitch {
                buttonIcon: "info"
                text: Translation.tr('Show "Locked" text')
                checked: Config.options.lock.showLockedText
                onCheckedChanged: Config.options.lock.showLockedText = checked
            }

            ConfigSwitch {
                buttonIcon: "shapes"
                text: Translation.tr('Use varying shapes for password characters')
                checked: Config.options.lock.materialShapeChars
                onCheckedChanged: Config.options.lock.materialShapeChars = checked
            }

            ConfigSwitch {
                buttonIcon: "blur_on"
                text: Translation.tr('Enable blur')
                checked: Config.options.lock.blur.enable
                onCheckedChanged: Config.options.lock.blur.enable = checked
            }

            ConfigSpinBox {
                icon: "loupe"
                text: Translation.tr("Extra wallpaper zoom (%)")
                value: Config.options.lock.blur.extraZoom * 100
                from: 1
                to: 150
                stepSize: 2
                onValueChanged: Config.options.lock.blur.extraZoom = value / 100
            }
        }
    }

    // ------------------------------------------------------------------------------------------------------
    ContentSection {
        icon: "login"
        title: Translation.tr("Login screen")

        ContentSubsection {
            title: Translation.tr("Greeter")
            tooltip: Translation.tr("The first login after booting always asks for the password: it also unlocks the keyring")

            ConfigSelectionArray {
                currentValue: Config.options.lock.login.greeter
                onSelected: newValue => {
                    Config.options.lock.login.greeter = newValue;
                    page.applyLoginChange();
                }
                options: [
                    { displayName: Translation.tr("Same as lock screen"), icon: "lock", value: "quickshell" },
                    { displayName: Translation.tr("sysc-greet"), icon: "terminal", value: "sysc" }
                ]
            }
        }

        ContentSubsection {
            title: Translation.tr("Show it on")

            ConfigSelectionArray {
                currentValue: Config.options.lock.login.monitors
                onSelected: newValue => {
                    Config.options.lock.login.monitors = newValue;
                    page.applyLoginChange();
                }
                options: [
                    { displayName: Translation.tr("Main monitor"), icon: "desktop_windows", value: "main" },
                    { displayName: Translation.tr("All enabled monitors"), icon: "desktop_landscape", value: "all" }
                ]
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                text: Translation.tr("Main = first monitor in Display order. Monitors disabled in Display stay off. With sysc-greet the other monitors show only the background")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                wrapMode: Text.Wrap
                color: GreeterSync.installError !== "" || GreeterSync.installState === "missing" || GreeterSync.installState === "stale"
                    ? Appearance.colors.colError : Appearance.colors.colSubtext
                text: GreeterSync.installError !== "" ? GreeterSync.installError
                    : GreeterSync.installState === "installing" ? Translation.tr("Installing…")
                    : GreeterSync.installState === "missing" ? Translation.tr("Not installed yet: press Install and type your password")
                    : GreeterSync.installState === "stale" ? Translation.tr("The shell changed since it was installed: press Update so the login screen matches")
                    : GreeterSync.installState === "ready" ? Translation.tr("Installed. Changes apply on the next login")
                    : Translation.tr("Checking…")
            }
            RippleButtonWithIcon {
                visible: (GreeterSync.installState === "missing" || GreeterSync.installState === "stale") && !page.askingPassword
                materialIcon: "download"
                mainText: GreeterSync.installState === "stale" ? Translation.tr("Update") : Translation.tr("Install")
                colBackground: Appearance.colors.colPrimaryContainer
                onClicked: page.askPassword()
            }
            RippleButtonWithIcon {
                visible: Config.options.lock.login.greeter === "quickshell"
                materialIcon: "visibility"
                mainText: Translation.tr("Preview")
                onClicked: Quickshell.execDetached(["qs", "-p", Quickshell.shellPath("greeter.qml")])
                StyledToolTip {
                    text: Translation.tr("Press Enter to close it")
                }
            }
        }

        SudoPasswordPrompt {
            id: installPrompt
            visible: page.askingPassword && GreeterSync.installState !== "ready"
            Layout.fillWidth: true
            confirmText: GreeterSync.installState === "stale" ? Translation.tr("Update") : Translation.tr("Install")
            busy: GreeterSync.installState === "installing"
            errorText: GreeterSync.wrongPassword ? Translation.tr("Wrong password") : ""
            onSubmitted: password => GreeterSync.install(password)
            onCancelled: page.askingPassword = false
        }
    }

    // ------------------------------------------------------------------------------------------------------
    ContentSection {
        icon: "fingerprint"
        title: Translation.tr("Fingerprint")

        StyledText {
            visible: page.fprintState !== "ready"
            Layout.fillWidth: true
            Layout.leftMargin: 8
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: page.fprintState === "missing" ? Translation.tr("fprintd is not installed (sudo pacman -S fprintd)")
                : page.fprintState === "noreader" ? Translation.tr("No fingerprint reader found on this computer")
                : Translation.tr("Checking…")
        }

        ColumnLayout {
            visible: page.fprintState === "ready"
            Layout.fillWidth: true
            spacing: 8

            ConfigSwitch {
                buttonIcon: "lock_open"
                text: Translation.tr("Unlock the lock screen with fingerprint")
                checked: Config.options.lock.fingerprint.enable
                onCheckedChanged: Config.options.lock.fingerprint.enable = checked
                StyledToolTip {
                    text: Translation.tr("The login screen always asks for the password: a fingerprint cannot unlock the keyring")
                }
            }

            ContentSubsection {
                title: Translation.tr("Saved fingers")

                StyledText {
                    visible: page.enrolledFingers.length === 0
                    Layout.leftMargin: 8
                    color: Appearance.colors.colSubtext
                    text: Translation.tr("None yet")
                }
                Repeater {
                    model: page.enrolledFingers
                    delegate: RowLayout {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        MaterialSymbol {
                            text: "fingerprint"
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: page.fingerNames[modelData] ?? modelData
                        }
                        RippleButtonWithIcon {
                            materialIcon: "delete"
                            mainText: Translation.tr("Delete")
                            enabled: page.enrollingFinger === ""
                            onClicked: {
                                deleteProc.command = ["fprintd-delete", SystemInfo.username, "-f", modelData];
                                deleteProc.running = true;
                            }
                        }
                    }
                }
            }

            ContentSubsection {
                title: Translation.tr("Add a finger")

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: Object.keys(page.fingerNames).filter(finger => !page.enrolledFingers.includes(finger))
                        delegate: RippleButtonWithIcon {
                            required property string modelData
                            materialIcon: "add"
                            mainText: page.fingerNames[modelData]
                            enabled: page.enrollingFinger === ""
                            onClicked: page.enroll(modelData)
                        }
                    }
                }

                RowLayout {
                    visible: page.enrollingFinger !== "" || page.enrollMessage !== ""
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    spacing: 10
                    MaterialSymbol {
                        text: "fingerprint"
                        iconSize: Appearance.font.pixelSize.hugeass
                        color: page.enrollingFinger !== "" ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: page.enrollMessage
                        }
                        StyledText {
                            visible: page.enrollingFinger !== ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            text: Translation.tr("Readings: %1").arg(page.enrollPasses)
                        }
                    }
                    RippleButtonWithIcon {
                        visible: page.enrollingFinger !== ""
                        materialIcon: "close"
                        mainText: Translation.tr("Cancel")
                        onClicked: enrollProc.signal(15)
                    }
                }
            }
        }
    }
}
