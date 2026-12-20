import QtQuick
import qs.common
import qs.common.widgets

// Una tecla de un atajo (nombre crudo de Hyprland): Super con el ícono del botón de inicio, flechas y teclas
// multimedia como íconos, botones del mouse dibujados con el botón resaltado; el resto, texto.
Rectangle {
    id: cap
    property string key
    property string label
    readonly property bool isSuper: key === "SUPER" || key === "SUPER_L" || key === "SUPER_R"
    readonly property string icon: ({
        Left: "arrow_back", Right: "arrow_forward", Up: "arrow_upward", Down: "arrow_downward",
        Return: "keyboard_return", Space: "space_bar", BackSpace: "backspace",
        XF86AudioRaiseVolume: "volume_up", XF86AudioLowerVolume: "volume_down", XF86AudioMute: "volume_off",
        XF86AudioMicMute: "mic_off", XF86AudioPlay: "play_arrow", XF86AudioPause: "pause", XF86AudioNext: "skip_next",
        XF86AudioPrev: "skip_previous", XF86AudioStop: "stop", XF86MonBrightnessUp: "brightness_high",
        XF86MonBrightnessDown: "brightness_low", XF86Calculator: "calculate"
    })[key] ?? ""
    // Botón del mouse a resaltar; rueda con su flecha; los laterales llevan su nombre
    readonly property string button: ({ "mouse:272": "left", "mouse:273": "right", "mouse:274": "middle",
        mouse_up: "wheel", mouse_down: "wheel", "mouse:275": "side", "mouse:276": "side" })[key] ?? ""
    readonly property string extraIcon: ({ mouse_up: "arrow_upward", mouse_down: "arrow_downward" })[key] ?? ""
    readonly property string text: isSuper || icon !== "" ? "" : button === "side" ? ({ "mouse:275": "Back", "mouse:276": "Fwd" })[key]
        : button !== "" ? "" : label

    implicitWidth: Math.max(implicitHeight, content.implicitWidth + Theme.s(12))
    implicitHeight: Theme.s(24)
    radius: Theme.radiusSmall
    color: Theme.layer3
    border.width: 1
    border.color: Theme.outlineDim

    Row {
        id: content
        anchors.centerIn: parent
        spacing: Theme.s(3)
        StartIcon { visible: cap.isSuper; size: Theme.s(14); anchors.verticalCenter: parent.verticalCenter }
        // Mouse: cuerpo redondeado, línea entre botones y el que se usa relleno
        Rectangle {
            id: mouse
            visible: cap.button !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.s(11); height: Theme.s(16); radius: width / 2
            color: "transparent"; border.width: Math.max(1, Theme.s(1.2)); border.color: Theme.textHi
            readonly property real split: height * 0.42
            Item {
                visible: cap.button === "left" || cap.button === "right"
                x: cap.button === "right" ? mouse.width / 2 : 0
                width: mouse.width / 2; height: mouse.split
                clip: true
                Rectangle { x: -parent.x; width: mouse.width; height: mouse.height; radius: mouse.radius; color: Theme.primary }
            }
            Rectangle { x: mouse.width / 2 - width / 2; y: 0; width: Math.max(1, Theme.s(1)); height: mouse.split; color: Theme.textHi }
            Rectangle { width: mouse.width; y: mouse.split; height: Math.max(1, Theme.s(1)); color: Theme.textHi }
            Rectangle {
                visible: cap.button === "middle" || cap.button === "wheel"
                x: (mouse.width - width) / 2; y: Theme.s(2.5)
                width: Theme.s(3); height: Theme.s(5); radius: width / 2
                color: Theme.primary
            }
            Rectangle {
                visible: cap.button === "side"
                x: -width / 2; y: mouse.split + Theme.s(1.5)
                width: Theme.s(3); height: Theme.s(4); radius: width / 2
                color: Theme.primary
            }
        }
        Icon {
            visible: text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: cap.icon !== "" ? cap.icon : cap.extraIcon
            size: cap.icon !== "" ? Theme.s(15) : Theme.s(12)
            color: Theme.textHi
        }
        Label {
            visible: text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: cap.text ?? ""
            font.pixelSize: Theme.s(12); font.family: Theme.fontMono
            color: Theme.textHi
        }
    }
}
