import QtQuick
import qs.common
import qs.common.widgets

// Icons in a row that fade in and out while their neighbors slide. Give it a ScriptModel: with an array they'd all be
// rebuilt on every change, and couldn't animate.
Item {
    id: root
    property alias model: list.model
    property alias delegate: list.delegate
    readonly property int slot: Theme.s(25) + list.spacing
    anchors.verticalCenter: parent.verticalCenter
    height: Theme.s(25)
    visible: width > 0

    // An icon fades out in its place and only then the gap closes: both at once hid it under its neighbor
    readonly property int fullWidth: list.count * slot
    onFullWidthChanged: {
        resize.stop();
        wait.duration = fullWidth < width ? Theme.durFast : 0;
        resize.start();
    }
    SequentialAnimation {
        id: resize
        PauseAnimation { id: wait }
        Anim { target: root; property: "width"; to: root.fullWidth; duration: Theme.reduceMotion ? 0 : Theme.durNormal }
    }

    ListView {
        id: list
        // Two places to spare: a ListView doesn't animate what comes or goes outside its bounds
        width: (count + 2) * root.slot
        height: parent.height
        orientation: ListView.Horizontal
        interactive: false
        spacing: Theme.s(2)
        add: Transition {
            Anim { property: "opacity"; from: 0; to: 1 }
            Anim { property: "scale"; from: Theme.reduceMotion ? 1 : 0.4; to: 1 }
        }
        remove: Transition {
            Anim { property: "opacity"; to: 0; duration: Theme.durFast; easing.bezierCurve: Theme.curveAccel }
            Anim { property: "scale"; to: Theme.reduceMotion ? 1 : 0.4; duration: Theme.durFast; easing.bezierCurve: Theme.curveAccel }
        }
        removeDisplaced: Transition {
            SequentialAnimation {
                PauseAnimation { duration: Theme.durFast }
                Anim { property: "x"; duration: Theme.reduceMotion ? 0 : Theme.durNormal }
            }
            // One pushed aside while it was still arriving would stay half drawn
            Anim { properties: "opacity,scale"; to: 1 }
        }
        displaced: Transition {
            Anim { property: "x"; duration: Theme.reduceMotion ? 0 : Theme.durNormal }
            Anim { properties: "opacity,scale"; to: 1 }
        }
    }
}
