pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.UPower
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.background

// Lo que se ve en cada monitor bloqueado (y en la pantalla de inicio, greeter.qml): fondo desenfocado, reloj,
// campo de contraseña y apagado.
// Arranca igual que el escritorio (fondo nítido, reloj en su lugar) y de ahí desenfoca y lleva el reloj al centro.
Item {
    id: root
    required property var lock
    property var screen
    readonly property bool isMain: screen?.name === Screens.mainName

    // Entrada: el fondo se acerca y desenfoca, el reloj va al centro y el resto sube con un fundido.
    // Al desbloquear (lock.leaving) lo mismo al revés y más rápido; el greeter no tiene `leaving`
    property real appear: 0
    readonly property bool leaving: root.lock.leaving ?? false
    Component.onCompleted: appear = 1
    onLeavingChanged: appear = leaving ? 0 : 1
    Behavior on appear {
        NumberAnimation {
            duration: root.leaving ? 420 : 700
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.leaving ? Theme.curveAccel : Theme.curveDecel
        }
    }

    Connections {
        target: root.lock
        function onRefocus() { input.forceActiveFocus(); }
        function onFailCountChanged() { shake.restart(); }
    }

    // --- fondo ---
    Image {
        id: wall
        anchors.fill: parent
        source: { const p = IiConfig.wallpaperFor(root.screen?.name ?? ""); return p ? "file://" + p : ""; }
        fillMode: Image.PreserveAspectCrop
        // Sin carga asíncrona: el primer cuadro ya tiene que ser el escritorio, si no se ve un destello
        asynchronous: false
        sourceSize: Qt.size(root.width, root.height)
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: wall
        scale: 1 + 0.06 * root.appear
        blurEnabled: Config.options.lock.blur
        blur: root.appear
        blurMax: 64
        saturation: 0.15 * root.appear
        brightness: -0.12 * root.appear
    }
    Rectangle {
        anchors.fill: parent
        opacity: root.appear
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.25) }
            GradientStop { position: 1; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.7) }
        }
    }

    // Clic en cualquier lado = devolver el foco al campo
    MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

    // --- arriba: estado ---
    Row {
        anchors { top: parent.top; right: parent.right; margins: Theme.s(24) }
        spacing: Theme.s(14)
        opacity: root.appear
        readonly property var battery: UPower.displayDevice
        Row {
            visible: parent.battery?.isLaptopBattery ?? false
            spacing: Theme.s(4)
            Icon { text: "battery_full"; color: Theme.text; anchors.verticalCenter: parent.verticalCenter }
            Label { text: Math.round((parent.parent.battery?.percentage ?? 0) * 100) + "%"; anchors.verticalCenter: parent.verticalCenter }
        }
        Icon { text: "lock"; fill: true; color: Theme.textDim }
    }

    // --- centro: reloj, el mismo widget del escritorio. Si en este monitor está en el escritorio, sale
    // de ahí; si no, aparece ya centrado ---
    ClockFace {
        id: face
        screenName: root.screen?.name ?? ""
        readonly property real centerX: (root.width - width) / 2
        readonly property real centerY: root.height * 0.68 - passwordBox.height / 2 - Theme.s(48) - height
        readonly property bool slides: onDesktop && !Theme.reduceMotion
        readonly property real fromX: slides ? desktopX(root.width) : centerX
        readonly property real fromY: slides ? desktopY(root.height) : centerY + (Theme.reduceMotion ? 0 : Theme.s(40))
        x: fromX + (centerX - fromX) * root.appear
        y: fromY + (centerY - fromY) * root.appear
        opacity: slides ? 1 : root.appear
    }

    // --- contraseña ---
    Item {
        id: passwordBox
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: parent.height * 0.18 + (Theme.reduceMotion ? 0 : (1 - root.appear) * Theme.s(40))
        width: Theme.s(340)
        height: Theme.s(50)
        opacity: root.appear

        SequentialAnimation {
            id: shake
            loops: 1
            NumberAnimation { target: pill; property: "x"; to: -Theme.s(12); duration: 50 }
            NumberAnimation { target: pill; property: "x"; to: Theme.s(10); duration: 70 }
            NumberAnimation { target: pill; property: "x"; to: -Theme.s(6); duration: 70 }
            NumberAnimation { target: pill; property: "x"; to: 0; duration: 90; easing.type: Easing.OutCubic }
        }

        Rectangle {
            id: pill
            width: parent.width; height: parent.height
            radius: Theme.radiusCard
            color: Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.85)
            border.width: 1
            border.color: root.lock.failed ? Theme.error : input.activeFocus ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.6) : Theme.line
            Behavior on border.color { ColorAnim {} }

            Avatar {
                id: avatar
                x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
                width: Theme.s(34); height: width
                lockScreen: true
                Rectangle {
                    anchors.fill: parent; radius: Theme.radiusControl
                    gradient: Gradient { GradientStop { position: 0; color: Qt.lighter(Theme.primaryContainer, 1.3) } GradientStop { position: 1; color: Theme.primaryContainer } }
                    Label { anchors.centerIn: parent; text: (root.lock.user || "?")[0].toUpperCase(); color: Theme.textOnPrimaryContainer; font.weight: Font.DemiBold; font.pixelSize: Theme.s(15) }
                }
            }

            TextInput {
                id: input
                anchors { left: avatar.right; leftMargin: Theme.s(12); right: actions.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                focus: true
                echoMode: TextInput.Password
                color: "transparent"
                selectionColor: "transparent"
                cursorVisible: false
                cursorDelegate: Item {}
                enabled: !root.lock.busy
                text: root.lock.text
                onTextEdited: root.lock.text = text
                onAccepted: root.lock.tryUnlock()
                Keys.onEscapePressed: e => { if (root.lock.text) root.lock.text = ""; else e.accepted = false; }
                Component.onCompleted: forceActiveFocus()
            }

            Label {
                anchors { left: input.left; verticalCenter: parent.verticalCenter }
                visible: root.lock.text.length === 0
                text: root.lock.busy ? "Checking…"
                    : root.lock.fingerprintReady && Config.options.lock.fingerprint ? "Password or fingerprint" : "Password"
                color: Theme.textDim
            }

            // Puntos de la contraseña: entran con un pequeño rebote. Un ListModel y no `model: length`,
            // que recrearía todos los puntos (y los haría parpadear) con cada letra
            ListModel { id: dots }
            Connections {
                target: root.lock
                function onTextChanged() {
                    const n = root.lock.text.length;
                    if (dots.count > n) dots.remove(n, dots.count - n);
                    while (dots.count < n) dots.append({ dot: true });
                }
            }
            Row {
                anchors { left: input.left; verticalCenter: parent.verticalCenter }
                spacing: Theme.s(6)
                clip: true
                width: input.width
                Repeater {
                    model: dots
                    Rectangle {
                        width: Theme.s(9); height: width; radius: width / 2
                        color: Theme.textHi
                        scale: 0
                        Component.onCompleted: scale = 1
                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                    }
                }
            }

            Row {
                id: actions
                anchors { right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                spacing: Theme.s(2)
                Icon {
                    visible: root.lock.fingerprintReady && Config.options.lock.fingerprint
                    text: "fingerprint"
                    color: Theme.primary
                    size: Theme.s(22)
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.s(34)
                }
                BarButton {
                    implicitWidth: Theme.s(38); implicitHeight: Theme.s(38)
                    baseColor: root.lock.text.length > 0 ? Theme.primary : "transparent"
                    onClicked: root.lock.tryUnlock()
                    Icon {
                        visible: !root.lock.busy
                        text: "arrow_forward"
                        color: root.lock.text.length > 0 ? Theme.textOnPrimary : Theme.textDim
                    }
                    Spinner { visible: root.lock.busy; color: Theme.textOnPrimary }
                }
            }
        }

        Label {
            anchors { top: pill.bottom; topMargin: Theme.s(10); horizontalCenter: parent.horizontalCenter }
            text: "Wrong password"
            color: Theme.error
            opacity: root.lock.failed ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
    }

    // --- abajo: música ---
    Rectangle {
        visible: !!Media.player && root.isMain
        anchors { bottom: parent.bottom; bottomMargin: Theme.s(28); horizontalCenter: parent.horizontalCenter }
        width: mediaRow.width + Theme.s(16); height: Theme.s(44)
        radius: Theme.radiusCard
        color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.7)
        opacity: root.appear
        Row {
            id: mediaRow
            x: Theme.s(8); anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.s(8)
            Icon { text: "music_note"; color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
            Label {
                width: Math.min(implicitWidth, Theme.s(320))
                text: [Media.player?.trackTitle, Media.player?.trackArtist].filter(Boolean).join(" · ")
                anchors.verticalCenter: parent.verticalCenter
            }
            BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); onClicked: Media.player?.previous()
                Icon { text: "skip_previous"; fill: true } }
            BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); onClicked: Media.player?.togglePlaying()
                Icon { text: Media.player?.isPlaying ? "pause" : "play_arrow"; fill: true } }
            BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); onClicked: Media.player?.next()
                Icon { text: "skip_next"; fill: true } }
        }
    }

    // --- abajo a la derecha: apagado ---
    Row {
        anchors { bottom: parent.bottom; right: parent.right; margins: Theme.s(24) }
        spacing: Theme.s(6)
        opacity: root.appear
        component PowerButton: BarButton {
            id: pb
            property string icon
            property string tip
            implicitWidth: Theme.s(44); implicitHeight: Theme.s(44)
            Icon { text: pb.icon; size: Theme.s(20); color: Theme.text }
            tooltip: pb.tip
        }
        PowerButton { icon: "dark_mode"; tip: "Sleep"; onClicked: Session.suspend() }
        PowerButton { icon: "restart_alt"; tip: "Restart"; onClicked: Session.reboot() }
        PowerButton { icon: "power_settings_new"; tip: "Shut down"; onClicked: Session.poweroff() }
    }
}
