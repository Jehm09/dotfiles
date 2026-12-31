pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Polkit agent: when an app asks for admin rights (mounting a disk, systemctl, Settings…) this
// password window shows up. Same style as the Settings popups (Modal.qml).
// There can only be one agent per session: if another has it (KDE, GNOME… or the previous shell still closing),
// SessionClaim closes it and this one registers again. In "alongside" mode it stays idle.
Scope {
    id: root
    LazyLoader {
        id: agentLoader
        active: true
        PolkitAgent {
            onIsRegisteredChanged: console.log("polkit: agent", isRegistered ? "registered" : "not registered")
        }
    }
    readonly property var agent: agentLoader.item
    readonly property bool registered: agent?.isRegistered ?? false
    readonly property bool active: agent?.isActive ?? false
    readonly property AuthFlow flow: agent?.flow ?? null

    // Retry (every 3 s at startup, then every minute): closes the other agent and recreates itself. Between
    // destroying and creating there's a pause so polkit releases the previous registration (otherwise they clash)
    property bool pendingReload: false
    Timer {
        id: retry
        property int tries: 0
        interval: tries < 10 ? 3000 : 60000
        repeat: true
        running: SessionClaim.enabled && !root.registered
        onTriggered: { tries++; root.pendingReload = true; SessionClaim.run(); }
    }
    Connections {
        target: SessionClaim
        function onFreed(what) { if (what === "polkit") root.pendingReload = true; }
        function onFinished() {
            if (root.pendingReload && !root.registered && !root.active) { agentLoader.active = false; recreate.restart(); }
            root.pendingReload = false;
        }
    }
    Timer { id: recreate; interval: 1000; onTriggered: agentLoader.active = true }
    readonly property string message: (flow?.message ?? "").replace(/\.$/, "")
    readonly property string prompt: {
        const p = (flow?.inputPrompt ?? "").trim().replace(/:$/, "");
        return p && p.toLowerCase() !== "password" ? p : (flow?.responseVisible ? "Answer" : "Password");
    }
    // Waiting for polkit's answer (after Enter) until it asks again or finishes
    property bool waiting: false
    property bool failedOnce: false
    Connections {
        target: root.flow
        function onAuthenticationFailed() { root.waiting = false; root.failedOnce = true; }
        function onIsResponseRequiredChanged() { if (root.flow.isResponseRequired) root.waiting = false; }
    }
    onFlowChanged: { waiting = false; failedOnce = false; }
    function submit(text) { if (!flow || waiting) return; waiting = true; flow.submit(text); }
    function cancel() { flow?.cancelAuthenticationRequest(); }

    FocusedScreen { id: fs; shown: root.active }

    LazyLoader {
        active: fs.alive

        PanelWindow {
            id: win
            property bool ready: false
            readonly property bool open: root.active && ready
            Component.onCompleted: { ready = true; field.forceActiveFocus(); }
            screen: fs.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:polkit"
            WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"
            mask: root.active ? null : noInput
            Region { id: noInput }

            Connections {
                target: root
                // Wrong password: cleared, shakes and gets focus back
                function onFailedOnceChanged() { if (root.failedOnce) { field.text = ""; shake.restart(); field.forceActiveFocus(); } }
                function onFlowChanged() { field.text = ""; field.forceActiveFocus(); }
            }

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: win.open ? 0.45 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.ms(200) } }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: shakeX
                property real shakeX: 0
                width: Theme.s(460)
                height: content.implicitHeight + Theme.s(36)
                radius: Theme.radiusWindow
                color: Theme.layer1
                border.width: 1; border.color: Theme.line
                opacity: win.open ? 1 : 0
                scale: win.open || Theme.reduceMotion ? 1 : 0.96
                Behavior on opacity { NumberAnimation { duration: Theme.ms(win.open ? 150 : 120) } }
                Behavior on scale { Anim { duration: Theme.ms(win.open ? 200 : 130) } }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: card; property: "shakeX"; to: Theme.s(-10); duration: 50 }
                    NumberAnimation { target: card; property: "shakeX"; to: Theme.s(8); duration: 70 }
                    NumberAnimation { target: card; property: "shakeX"; to: Theme.s(-5); duration: 60 }
                    NumberAnimation { target: card; property: "shakeX"; to: 0; duration: 60 }
                }

                Column {
                    id: content
                    x: Theme.s(20); y: Theme.s(18)
                    width: parent.width - Theme.s(40)
                    spacing: Theme.s(14)

                    // ---------- header ----------
                    Item {
                        width: parent.width; height: Math.max(Theme.s(40), headText.implicitHeight)
                        Rectangle {
                            id: badge
                            width: Theme.s(40); height: width; radius: Theme.radiusCard
                            color: Theme.primaryContainer
                            Icon { anchors.centerIn: parent; text: "shield_lock"; fill: true; size: Theme.s(22); color: Theme.textOnPrimaryContainer }
                        }
                        Column {
                            id: headText
                            anchors { left: badge.right; leftMargin: Theme.s(14); right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: Theme.s(3)
                            Label { width: parent.width; text: "Authentication required"; color: Theme.textHi; font.pixelSize: Theme.s(16); font.weight: Font.DemiBold }
                            Label {
                                width: parent.width
                                text: root.message || "An application wants administrator rights"
                                color: Theme.textDim; font.pixelSize: Theme.s(12.5)
                                wrapMode: Text.Wrap; elide: Text.ElideNone
                            }
                        }
                    }

                    // ---------- who + password ----------
                    Column {
                        width: parent.width
                        spacing: Theme.s(6)
                        Row {
                            spacing: Theme.s(8)
                            Avatar {
                                width: Theme.s(20); height: width
                                Rectangle {
                                    anchors.fill: parent; radius: Theme.s(6)
                                    color: Theme.layer3
                                    Label { anchors.centerIn: parent; text: (Quickshell.env("USER") || "?")[0].toUpperCase(); color: Theme.text; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold }
                                }
                            }
                            Label { anchors.verticalCenter: parent.verticalCenter; text: Quickshell.env("USER") || ""; color: Theme.text; font.pixelSize: Theme.s(12.5); font.weight: Font.Medium }
                        }
                        Rectangle {
                            width: parent.width; height: Theme.s(38)
                            radius: Theme.radiusControl
                            color: Theme.layer2
                            border.width: 1
                            border.color: root.failedOnce ? Theme.error : field.activeFocus ? Theme.primary : Theme.line
                            Behavior on border.color { ColorAnim {} }
                            Icon { id: keyIcon; x: Theme.s(11); anchors.verticalCenter: parent.verticalCenter; text: "key"; size: Theme.s(17); color: Theme.textDim }
                            TextInput {
                                id: field
                                anchors { left: keyIcon.right; leftMargin: Theme.s(9); right: eye.left; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                                echoMode: root.flow?.responseVisible || eye.reveal ? TextInput.Normal : TextInput.Password
                                passwordCharacter: "•"
                                enabled: !root.waiting
                                color: Theme.textHi
                                selectionColor: Theme.primaryContainer
                                selectedTextColor: Theme.textOnPrimaryContainer
                                font.family: Theme.font
                                font.pixelSize: Theme.s(14)
                                font.letterSpacing: echoMode === TextInput.Password ? Theme.s(1.5) : 0
                                clip: true
                                onAccepted: root.submit(text)
                                Keys.onEscapePressed: root.cancel()
                            }
                            Label {
                                anchors.fill: field
                                visible: field.text === ""
                                text: root.prompt
                                color: Theme.textDim; font.pixelSize: Theme.s(13.5)
                            }
                            BarButton {
                                id: eye
                                property bool reveal: false
                                visible: !root.flow?.responseVisible
                                anchors { right: parent.right; rightMargin: Theme.s(5); verticalCenter: parent.verticalCenter }
                                implicitWidth: Theme.s(28); implicitHeight: Theme.s(28)
                                tooltip: reveal ? "Hide" : "Show"
                                Icon { text: eye.reveal ? "visibility_off" : "visibility"; size: Theme.s(17); color: Theme.textDim }
                                onClicked: { reveal = !reveal; field.forceActiveFocus(); }
                            }
                        }
                        // polkit notice (e.g. "Sorry, try again") or our own error
                        Label {
                            width: parent.width
                            visible: text !== ""
                            text: root.failedOnce ? "Wrong password, try again" : (root.flow?.supplementaryMessage ?? "")
                            color: root.failedOnce || root.flow?.supplementaryIsError ? Theme.error : Theme.textDim
                            font.pixelSize: Theme.s(12)
                            wrapMode: Text.Wrap
                        }
                    }

                    // ---------- action and buttons ----------
                    Item {
                        width: parent.width; height: Theme.s(32)
                        Label {
                            anchors { left: parent.left; right: buttons.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                            text: root.flow?.actionId ?? ""
                            color: Theme.textDim; opacity: 0.7
                            font.family: Theme.fontMono; font.pixelSize: Theme.s(10.5)
                        }
                        Row {
                            id: buttons
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: Theme.s(8)
                            ActionButton { text: "Cancel"; onClicked: root.cancel() }
                            ActionButton {
                                primary: true
                                icon: "lock_open"
                                spinning: root.waiting
                                text: "Authenticate"
                                enabled: field.text !== "" && !root.waiting
                                onClicked: root.submit(field.text)
                            }
                        }
                    }
                }
            }
        }
    }
}
