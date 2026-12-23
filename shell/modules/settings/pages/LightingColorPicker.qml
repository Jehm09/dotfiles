pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import "lightingfx.js" as Fx

// Color de Lighting (mockup 15 A): del fondo (sigue al fondo), presets fijos o uno propio.
// value: hex o "wp:0|1|2" (primario/secundario/terciario del fondo). showCurrent: tarjeta con el color elegido.
Item {
    id: root
    property string value: "#ffffff"
    property bool showCurrent: true
    // Color 2 de la escena: "Auto" (valor "") deja que cada efecto elija su segundo color como antes
    property bool allowAuto: false
    signal picked(string value)

    readonly property string hex: value === "" ? "#808080" : String(Lighting.resolve(value))
    readonly property int wpIndex: value.startsWith("wp:") ? Number(value.slice(3)) : -1
    readonly property int presetIndex: wpIndex < 0 ? Fx.PRESETS.indexOf(value) : -1
    implicitHeight: Math.max(current.visible ? current.height : 0, groups.implicitHeight)

    component Swatch: Rectangle {
        id: sw
        property color tone
        property bool selected: false
        signal chosen()
        width: Theme.s(30); height: width; radius: width / 2
        color: tone
        scale: swHover.hovered ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 250 } }
        // Anillo de selección separado del color por un hueco, como en el mockup
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + Theme.s(8); height: width; radius: width / 2
            color: "transparent"; border.width: Theme.s(2); border.color: Theme.textHi
            opacity: sw.selected ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
        HoverHandler { id: swHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: sw.chosen() }
    }
    component GroupLabel: Row {
        property string icon
        property string text
        property string hint
        spacing: Theme.s(6)
        Icon { text: parent.icon; size: Theme.s(15); color: Theme.textDim; anchors.verticalCenter: parent.verticalCenter }
        Label { text: parent.text; color: Theme.textDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter }
        Label { text: parent.hint; color: Theme.outline; font.pixelSize: Theme.s(11); leftPadding: Theme.s(4); anchors.verticalCenter: parent.verticalCenter }
    }

    // ---------- el color elegido y de dónde sale ----------
    Rectangle {
        id: current
        visible: root.showCurrent
        width: Theme.s(200); height: curCol.implicitHeight + Theme.s(28)
        radius: Theme.radiusControl; color: Theme.layer2
        Column {
            id: curCol
            x: Theme.s(14); y: Theme.s(14); width: parent.width - Theme.s(28)
            spacing: Theme.s(10)
            Rectangle {
                width: parent.width; height: Theme.s(84); radius: Theme.radiusControl; color: root.hex
                Behavior on color { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }
            }
            Label { text: root.hex.toUpperCase(); color: Theme.textHi; font.family: Theme.fontMono; font.pixelSize: Theme.s(15); font.weight: Font.DemiBold }
            Rectangle {
                readonly property var src: root.wpIndex >= 0 ? ["wallpaper", "Wallpaper · " + ["primary", "secondary", "tertiary"][root.wpIndex]]
                    : root.presetIndex >= 0 ? ["palette", "Preset · " + Fx.PRESET_NAMES[root.presetIndex]] : ["colorize", "Custom"]
                height: Theme.s(22); width: srcRow.implicitWidth + Theme.s(18); radius: height / 2
                color: Theme.primaryContainer
                Row {
                    id: srcRow
                    anchors.centerIn: parent; spacing: Theme.s(5)
                    Icon { text: parent.parent.src[0]; size: Theme.s(14); color: Theme.textOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: parent.parent.src[1]; color: Theme.textOnPrimaryContainer; font.pixelSize: Theme.s(11); font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Label {
                width: parent.width; wrapMode: Text.Wrap
                text: root.wpIndex >= 0 ? "Follows the wallpaper: changes with it" : "Stays this color"
                color: Theme.textDim; font.pixelSize: Theme.s(11.5)
            }
        }
    }

    // ---------- grupos ----------
    Column {
        id: groups
        anchors { left: current.visible ? current.right : parent.left; leftMargin: current.visible ? Theme.s(22) : 0; right: parent.right }
        spacing: Theme.s(14)

        Column {
            spacing: Theme.s(8)
            GroupLabel { icon: "wallpaper"; text: "From your wallpaper"; hint: "changes when you change the wallpaper" }
            Rectangle {
                width: wpRow.implicitWidth + Theme.s(12); height: wpRow.implicitHeight + Theme.s(12); radius: height / 2
                color: Theme.layer2; border.width: 1; border.color: Theme.line
                Row {
                    id: wpRow
                    x: Theme.s(6); y: Theme.s(6); spacing: Theme.s(8)
                    ClippingRectangle {
                        width: Theme.s(46); height: Theme.s(30); radius: Theme.s(6); color: Theme.layer3
                        Image {
                            anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true
                            sourceSize.width: Theme.s(92)
                            source: Wallpapers.current ? "file://" + IiConfig.display(Wallpapers.current) : ""
                        }
                    }
                    Repeater {
                        model: 3
                        Swatch {
                            required property int index
                            tone: Lighting.wallpaper[index]; selected: root.wpIndex === index
                            onChosen: root.picked("wp:" + index)
                        }
                    }
                    Item { width: Theme.s(2); height: 1 }
                }
            }
        }

        Column {
            spacing: Theme.s(8)
            GroupLabel { icon: "palette"; text: "Presets"; hint: "fixed colors" }
            Row {
                spacing: Theme.s(10)
                Repeater {
                    model: Fx.PRESETS
                    Swatch {
                        required property string modelData
                        required property int index
                        tone: modelData; selected: root.presetIndex === index
                        onChosen: root.picked(modelData)
                    }
                }
            }
        }

        Column {
            width: parent.width
            spacing: Theme.s(8)
            GroupLabel { icon: "colorize"; text: "Custom"; hint: "any color" }
            Row {
                spacing: Theme.s(10)
                // hex escrito a mano
                Rectangle {
                    width: Theme.s(120); height: Theme.s(30); radius: Theme.radiusControl
                    color: Theme.layer2; border.width: 1; border.color: hexIn.activeFocus ? Theme.primary : Theme.line
                    Rectangle { id: hexDot; x: Theme.s(9); anchors.verticalCenter: parent.verticalCenter; width: Theme.s(14); height: width; radius: Theme.s(4); color: root.hex }
                    TextInput {
                        id: hexIn
                        anchors { left: hexDot.right; leftMargin: Theme.s(7); right: parent.right; rightMargin: Theme.s(6); verticalCenter: parent.verticalCenter }
                        text: root.hex.toUpperCase(); color: Theme.textHi; font.family: Theme.fontMono; font.pixelSize: Theme.s(12.5)
                        onEditingFinished: { const v = text.trim().replace(/^#?/, "#"); if (/^#[0-9a-fA-F]{6}$/.test(v)) root.picked(v.toLowerCase()); }
                    }
                }
                BarButton {
                    implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                    onClicked: {
                        if (!wheel.shown) {
                            const c = Qt.color(root.hex);
                            wheel.h = Math.max(0, c.hsvHue); wheel.s = c.hsvSaturation; wheel.v = c.hsvValue;
                        }
                        wheel.shown = !wheel.shown;
                    }
                    Icon { text: "colorize"; size: Theme.s(16); color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Pick…"; anchors.verticalCenter: parent.verticalCenter }
                }
                BarButton {
                    visible: root.allowAuto
                    implicitHeight: Theme.s(30); padding: Theme.s(12)
                    baseColor: root.value === "" ? Theme.primaryContainer : Theme.layer2
                    tooltip: "Each effect picks its own second color, as before"
                    onClicked: root.picked("")
                    Icon { text: "auto_fix"; size: Theme.s(16); color: root.value === "" ? Theme.textOnPrimaryContainer : Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Auto"; color: root.value === "" ? Theme.textOnPrimaryContainer : Theme.text; anchors.verticalCenter: parent.verticalCenter }
                }
                // Selector: saturación/brillo y tono
                Rectangle {
                    id: wheel
                    property bool shown: false
                    property real h: 0.6
                    property real s: 0.8
                    property real v: 0.95
                    function emit() { root.picked(String(Qt.hsva(h, s, v, 1)).toLowerCase()); }
                    visible: opacity > 0
                    opacity: shown ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                    width: wheelRow.implicitWidth + Theme.s(20); height: wheelRow.implicitHeight + Theme.s(20)
                    radius: Theme.radiusControl; color: Theme.layer2; border.width: 1; border.color: Theme.line
                    Row {
                        id: wheelRow
                        x: Theme.s(10); y: Theme.s(10); spacing: Theme.s(10)
                        Rectangle {
                            id: sv
                            width: Theme.s(180); height: Theme.s(120); radius: Theme.s(6)
                            color: Qt.hsva(wheel.h, 1, 1, 1)
                            Rectangle { anchors.fill: parent; radius: parent.radius
                                gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "white" } GradientStop { position: 1; color: "#00ffffff" } } }
                            Rectangle { anchors.fill: parent; radius: parent.radius
                                gradient: Gradient { GradientStop { position: 0; color: "#00000000" } GradientStop { position: 1; color: "black" } } }
                            Rectangle {
                                x: wheel.s * sv.width - width / 2; y: (1 - wheel.v) * sv.height - height / 2
                                width: Theme.s(12); height: width; radius: width / 2
                                color: "transparent"; border.width: Theme.s(2); border.color: "white"
                            }
                            MouseArea {
                                anchors.fill: parent; preventStealing: true; cursorShape: Qt.CrossCursor
                                function at(m) { wheel.s = Math.max(0, Math.min(1, m.x / width)); wheel.v = 1 - Math.max(0, Math.min(1, m.y / height)); wheel.emit(); }
                                onPressed: m => at(m)
                                onPositionChanged: m => { if (pressed) at(m); }
                            }
                        }
                        Rectangle {
                            id: hue
                            width: Theme.s(14); height: sv.height; radius: width / 2
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#ff0000" } GradientStop { position: 0.17; color: "#ffff00" }
                                GradientStop { position: 0.33; color: "#00ff00" } GradientStop { position: 0.5; color: "#00ffff" }
                                GradientStop { position: 0.67; color: "#0000ff" } GradientStop { position: 0.83; color: "#ff00ff" }
                                GradientStop { position: 1; color: "#ff0000" }
                            }
                            Rectangle {
                                x: -Theme.s(3); width: parent.width + Theme.s(6); height: Theme.s(6); radius: height / 2
                                y: wheel.h * hue.height - height / 2
                                color: "transparent"; border.width: Theme.s(2); border.color: "white"
                            }
                            MouseArea {
                                anchors.fill: parent; preventStealing: true; cursorShape: Qt.SizeVerCursor
                                function at(m) { wheel.h = Math.max(0, Math.min(0.999, m.y / height)); wheel.emit(); }
                                onPressed: m => at(m)
                                onPositionChanged: m => { if (pressed) at(m); }
                            }
                        }
                    }
                }
            }
            Row {
                spacing: Theme.s(5)
                Icon { text: "info"; size: Theme.s(14); color: Theme.outline; anchors.verticalCenter: parent.verticalCenter }
                Label { text: "The lights show the pure color (corrected for LEDs), so a soft red stays red instead of pink"; color: Theme.outline; font.pixelSize: Theme.s(11); anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
