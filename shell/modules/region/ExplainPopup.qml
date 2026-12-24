pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common
import qs.common.widgets
import qs.services

// Traducción al lado de la región elegida con Explain (services/Explain.qml): del color de la página, con el texto
// en negro o blanco según ella, para que se lea como parte del cómic. Solo la traducción; el botón de abajo
// despliega el original y las expresiones explicadas. Deja pasar los clics fuera de la tarjeta.
Variants {
    model: Quickshell.screens

    LazyLoader {
        id: loader
        required property ShellScreen modelData
        active: Explain.active && Explain.screenName === modelData.name

        PanelWindow {
            id: win
            screen: loader.modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "shell:explain"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region { item: card }

            readonly property real margin: Theme.s(12)
            readonly property real pad: Theme.s(14)
            // Texto negro sobre páginas claras y blanco sobre oscuras
            readonly property bool light: Explain.bg.hslLightness > 0.55
            readonly property color fg: light ? "#1c1c1e" : "#f2f2f4"
            readonly property color fgDim: Qt.rgba(fg.r, fg.g, fg.b, 0.6)
            readonly property real hoverAlpha: 0.08

            Rectangle {
                id: card
                x: Explain.card.x + (1 - appear) * Theme.s(-8)
                y: Math.max(win.margin, Math.min(Explain.card.y, win.height - height - win.margin))
                width: Explain.card.w
                height: Math.min(content.implicitHeight + 2 * win.pad, win.height - 2 * win.margin)
                radius: Theme.radiusCard
                color: Explain.bg
                Behavior on color { ColorAnim {} }
                border.width: 1
                border.color: Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.16)
                Behavior on height { enabled: !Theme.reduceMotion; NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutCubic } }
                clip: true

                property real appear
                opacity: appear
                NumberAnimation on appear { from: 0; to: 1; duration: Theme.reduceMotion ? 0 : Theme.durFast; easing.type: Easing.OutCubic }

                Flickable {
                    anchors.fill: parent
                    anchors.margins: win.pad
                    contentHeight: content.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height

                    Column {
                        id: content
                        width: parent.width
                        spacing: Theme.s(10)

                        // Traducción (o estado) y cerrar
                        Item {
                            width: parent.width
                            height: Math.max(body.implicitHeight, closeBtn.height)
                            Column {
                                id: body
                                width: parent.width - closeBtn.width - Theme.s(8)
                                spacing: Theme.s(6)
                                Row {
                                    visible: Explain.status === "loading"
                                    spacing: Theme.s(8)
                                    height: closeBtn.height
                                    Spinner { size: Theme.s(16); color: win.fgDim; anchors.verticalCenter: parent.verticalCenter }
                                    Label { text: "Translating…"; color: win.fgDim; anchors.verticalCenter: parent.verticalCenter }
                                }
                                Label {
                                    visible: Explain.status !== "loading"
                                    width: parent.width
                                    text: Explain.status === "error" ? Explain.error
                                        : Explain.translation || "No text found in the selection"
                                    color: Explain.status === "error" ? Theme.error : Explain.translation ? win.fg : win.fgDim
                                    font.pixelSize: Theme.s(15)
                                    lineHeight: 1.15
                                    wrapMode: Text.Wrap
                                    elide: Text.ElideNone
                                }
                            }
                            Rectangle {
                                id: closeBtn
                                anchors.right: parent.right
                                width: Theme.s(26); height: width; radius: Theme.radiusSmall
                                color: closeMouse.containsMouse ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, win.hoverAlpha) : "transparent"
                                Icon { anchors.centerIn: parent; text: "close"; size: Theme.s(16); color: win.fgDim }
                                MouseArea { id: closeMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Explain.close() }
                            }
                        }

                        // Ver la explicación: original y expresiones
                        Rectangle {
                            visible: Explain.status === "ready" && Explain.translation !== ""
                            width: moreRow.implicitWidth + Theme.s(16); height: Theme.s(28); radius: Theme.radiusSmall
                            color: moreMouse.containsMouse ? Qt.rgba(win.fg.r, win.fg.g, win.fg.b, win.hoverAlpha)
                                : Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.04)
                            Row {
                                id: moreRow
                                anchors.centerIn: parent
                                spacing: Theme.s(6)
                                Icon { text: "lightbulb"; fill: Explain.expanded; size: Theme.s(16); color: win.fgDim; anchors.verticalCenter: parent.verticalCenter }
                                Label {
                                    text: Explain.notes.length === 0 ? "Original"
                                        : Explain.notes.length === 1 ? "1 expression" : `${Explain.notes.length} expressions`
                                    color: win.fgDim; font.pixelSize: Theme.s(12); anchors.verticalCenter: parent.verticalCenter
                                }
                                Icon { text: Explain.expanded ? "expand_less" : "expand_more"; size: Theme.s(16); color: win.fgDim; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea { id: moreMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Explain.expanded = !Explain.expanded }
                        }

                        Column {
                            visible: Explain.expanded && Explain.status === "ready"
                            width: parent.width
                            spacing: Theme.s(10)
                            Label {
                                width: parent.width
                                text: Explain.original
                                color: win.fgDim
                                font.italic: true
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                            }
                            Rectangle { visible: Explain.notes.length > 0; width: parent.width; height: 1; color: Qt.rgba(win.fg.r, win.fg.g, win.fg.b, 0.12) }
                            Repeater {
                                model: Explain.notes
                                delegate: Column {
                                    required property var modelData
                                    width: parent.width
                                    spacing: Theme.s(2)
                                    Label { width: parent.width; text: modelData.term; color: win.fg; font.weight: Font.DemiBold; wrapMode: Text.Wrap; elide: Text.ElideNone }
                                    Label { width: parent.width; text: modelData.meaning; color: win.fgDim; wrapMode: Text.Wrap; elide: Text.ElideNone; lineHeight: 1.1 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
