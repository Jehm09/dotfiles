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
                visible: (root.notification?.actions?.length ?? 0) > 0
                width: parent.width
                spacing: Theme.s(6)
                topPadding: Theme.s(6)
                Repeater {
                    model: root.notification?.actions ?? []
                    delegate: BarButton {
                        required property var modelData
                        baseColor: Theme.layer4
                        padding: Theme.s(10)
                        Label { text: modelData.text; font.pixelSize: Theme.s(12) }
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
