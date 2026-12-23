import QtQuick
import qs.common
import "lightingfx.js" as Fx

// Aro de un ventilador o de la bomba LINK en la vista previa de Lighting: cada LED con el color que le da
// OpenLinkHub (Fx.ring). preview: el CasePreview (look, tiempo, velocidad, brillo).
Rectangle {
    id: ringItem
    required property Item preview
    property real thickness
    property bool hub: true
    property int fan: 0                 // qué ventilador es (Color warp le da a cada uno su color)
    property string slot: ""            // dónde está (Split y Fade across)
    readonly property var look: Object.assign({}, ringItem.preview.link, Fx.place(ringItem.slot, ringItem.preview.layout),
        { level: ringItem.preview.level })
    readonly property int leds: 24
    height: width; radius: width / 2
    color: "#0d0d12"
    border.width: thickness; border.color: Fx.OFF
    opacity: 0.35 + 0.65 * ringItem.preview.glow
    Rectangle { visible: ringItem.hub; anchors.centerIn: parent; width: parent.width * 0.32; height: width; radius: width / 2; color: Theme.layer3 }
    Repeater {
        model: ringItem.leds
        Rectangle {
            required property int index
            readonly property real a: index / ringItem.leds * 2 * Math.PI - Math.PI / 2
            readonly property real r: ringItem.width / 2 - ringItem.thickness / 2
            width: Math.max(ringItem.thickness * 1.15, 2 * Math.PI * r / ringItem.leds * 1.1); height: ringItem.thickness * 1.15; radius: height / 2
            rotation: a * 180 / Math.PI + 90
            x: ringItem.width / 2 + Math.cos(a) * r - width / 2
            y: ringItem.height / 2 + Math.sin(a) * r - height / 2
            color: Fx.ring(ringItem.look, index, ringItem.leds, ringItem.preview.time, ringItem.preview.speed, ringItem.preview.wp, ringItem.fan)
        }
    }
}
