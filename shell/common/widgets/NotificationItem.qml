import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.common
import qs.services

// A notification: matching icon (never broken), app, time, title, body and actions.
// Used the same way in popups and in the sidebar.
Rectangle {
    id: root
    required property var notification
    property bool popup: false
    property date now: new Date()
    signal dismissed()

    readonly property bool critical: notification?.urgency === NotificationUrgency.Critical
    implicitHeight: content.implicitHeight + Theme.s(20)
    radius: Theme.radiusControl
    color: popup ? Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.97) : Theme.layer3
    border.width: popup || critical ? 1 : 0
    border.color: critical ? Theme.error : Theme.line

    HoverHandler { id: hover }

    Row {
        id: content
        x: Theme.s(10); y: Theme.s(10)
        width: parent.width - Theme.s(20)
        spacing: Theme.s(10)

        Rectangle {
            width: Theme.s(32); height: width; radius: Theme.s(8)
            color: Theme.layer4
            clip: true
            AppIcon {
                anchors.centerIn: parent
                size: iconIsImage ? parent.width : Theme.s(18)
                readonly property bool iconIsImage: source.startsWith("file://") || source.startsWith("image://qsimage")
                source: AppIcons.forNotification(root.notification)
                fallback: AppIcons.symbolFor(root.notification?.appName, root.notification?.summary, AppIcons.notificationIconName(root.notification))
                tint: root.critical ? Theme.error : Theme.primary
            }
        }

        Column {
            width: parent.width - Theme.s(42)
            spacing: Theme.s(2)
            Item {
                width: parent.width; height: Theme.s(18)
                Label {
                    anchors.left: parent.left; anchors.right: when.left; anchors.rightMargin: Theme.s(8)
                    text: root.notification?.summary || root.notification?.appName || ""
                    color: Theme.textHi; font.weight: Font.Medium
                }
                Label {
                    id: when
                    anchors.right: parent.right; anchors.rightMargin: closeBtn.visible ? closeBtn.width + Theme.s(4) : 0
                    text: [root.notification?.appName, Notifs.timeAgo(root.notification, root.now)].filter(Boolean).join(" · ")
                    color: Theme.outline; font.pixelSize: Theme.s(11)
                }
                BarButton {
                    id: closeBtn
                    visible: hover.hovered || root.popup
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: Theme.s(20); implicitHeight: Theme.s(20)
                    Icon { text: "close"; size: Theme.s(15); color: Theme.textDim }
                    onClicked: root.dismissed()
                }
            }
            Label {
                visible: text !== ""
                width: parent.width
                text: root.notification?.body ?? ""
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: root.popup ? 3 : 2
                color: Theme.text
                font.pixelSize: Theme.s(12.5)
                onLinkActivated: link => Qt.openUrlExternally(link)
            }
            Flow {
                id: actionsFlow
                // "default" isn't a button: it's what clicking the notification does (freedesktop spec).
                // Electron apps (Discord) send it with an empty label.
                readonly property var buttons: (root.notification?.actions ?? [])
                    .filter(a => a.identifier !== "default" && (a.text ?? "").trim() !== "")
                readonly property int count: buttons.length
                readonly property real buttonPadding: Theme.s(10)
                // Same-width buttons: one row if every label fits, otherwise two per row (a lone last one takes the row)
                readonly property real oneRowWidth: (width - spacing * (count - 1)) / Math.max(1, count)
                readonly property int columns: buttons.every(b => naturalWidth(b.text) <= oneRowWidth) ? count : Math.min(count, 2)
                function naturalWidth(text) { return metrics.advanceWidth(text) + buttonPadding * 2; }
                function widthFor(i) {
                    if (i === count - 1 && count % columns === 1 && columns > 1) return width;
                    return Math.floor((width - spacing * (columns - 1)) / Math.max(1, columns));
                }
                FontMetrics { id: metrics; font.family: Theme.font; font.pixelSize: Theme.s(12) }
                visible: count > 0
                width: parent.width
                spacing: Theme.s(6)
                topPadding: Theme.s(6)
                Repeater {
                    model: actionsFlow.buttons
                    delegate: BarButton {
                        id: actionButton
                        required property var modelData
                        required property int index
                        width: actionsFlow.widthFor(index)
                        baseColor: Theme.layer4
                        padding: actionsFlow.buttonPadding
                        // Emoji-only label (Discord's quick reaction): Qt doesn't fall back to the emoji font for a lone
                        // regional indicator (🇦), so the whole label uses it (fontconfig's "emoji" alias)
                        readonly property bool emojiOnly: /^[\u{1F000}-\u{1FAFF}\u2600-\u27BF\uFE0F\u200D\u20E3\s]+$/u.test(modelData.text)
                        Label {
                            text: actionButton.modelData.text
                            font.pixelSize: Theme.s(12)
                            font.family: actionButton.emojiOnly ? "emoji" : Theme.font
                            width: Math.min(implicitWidth, actionButton.width - actionButton.padding * 2)
                        }
                        onClicked: modelData.invoke()
                    }
                }
            }
        }
    }

    // Click on the body: default action if there is one
    TapHandler {
        onTapped: {
            const def = root.notification?.actions?.find(a => a.identifier === "default");
            if (def) def.invoke();
        }
    }
}
