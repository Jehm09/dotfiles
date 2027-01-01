import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.common
import qs.services

// A notification: the icon of its kind (the app's own only when the kind is unknown), title, time, body and actions. A long body
// opens with its arrow. As a popup it's a panel of its own; in the list, a row on the panel.
Rectangle {
    id: root
    required property var notification
    property bool popup: false
    property date now: new Date()
    signal dismissed()
    property string dismissTip: "Dismiss"
    property bool expanded: false
    readonly property int pad: Theme.s(popup ? 14 : 10)
    readonly property int iconSize: Theme.s(38)

    readonly property bool critical: notification?.urgency === NotificationUrgency.Critical
    implicitHeight: content.implicitHeight + pad * 2
    radius: popup ? Math.round(Theme.radiusWindow * 1.6) : Theme.radiusCard
    color: popup ? Theme.bg : hover.hovered ? Theme.layer2 : "transparent"
    Behavior on color { ColorAnim { duration: Theme.durFast } }
    border.width: popup || critical ? 1 : 0
    border.color: critical ? Theme.error : Theme.line

    HoverHandler { id: hover }
    // A song identified by the shell (Toggles.qml): its buttons live here, not in the notification, so using one doesn't close it
    readonly property bool song: notification?.appName === "Music recognition" && /music_note$/.test(notification.image || notification.appIcon)
    readonly property var songActions: [
        { text: "Open in YouTube", invoke: () => {
            Qt.openUrlExternally("https://www.youtube.com/results?search_query=" + encodeURIComponent(`${notification.summary} ${notification.body}`));
            GlobalState.panel = "";
        } },
        { text: "Copy name", copies: true, invoke: () => {
            Quickshell.execDetached(["wl-copy", "--", `${notification.summary} - ${notification.body}`]);
            copied.restart();
        } }
    ]
    Timer { id: copied; interval: 1500 }      // the button says so meanwhile
    readonly property var kind: AppIcons.kindOf(notification)
    // Muted, so a list of several doesn't turn into a rainbow
    function toned(c) { return Qt.tint(Theme.bg, Qt.rgba(c.r, c.g, c.b, 0.42)); }

    Row {
        id: content
        x: root.pad; y: root.pad
        width: parent.width - root.pad * 2
        spacing: Theme.s(12)

        Rectangle {
            width: root.iconSize; height: width; radius: Theme.radiusCard
            color: root.critical ? root.toned(Theme.error) : root.kind ? root.toned(Theme[root.kind.tone]) : Theme.layer3
            clip: !root.kind
            Icon { visible: !!root.kind; anchors.centerIn: parent; text: root.kind?.icon ?? ""; size: Theme.s(20); fill: true; color: Theme.textHi }
            Loader {
                active: !root.kind
                anchors.centerIn: parent
                sourceComponent: AppIcon {
                    size: iconIsImage ? root.iconSize : Theme.s(22)
                    readonly property bool iconIsImage: source.startsWith("file://") || source.startsWith("image://qsimage")
                    source: AppIcons.forNotification(root.notification)
                    fallback: AppIcons.symbolFor(root.notification?.appName, root.notification?.summary, AppIcons.notificationIconName(root.notification))
                    tint: Theme.textHi
                }
            }
        }

        Column {
            width: parent.width - root.iconSize - parent.spacing
            spacing: Theme.s(2)
            Item {
                width: parent.width; height: Theme.s(20)
                Label {
                    anchors { left: parent.left; right: arrow.left; rightMargin: Theme.s(8); verticalCenter: parent.verticalCenter }
                    text: root.notification?.summary || root.notification?.appName || ""
                    color: Theme.textHi; font.weight: Font.DemiBold
                }
                BarButton {
                    id: arrow
                    visible: bodyLabel.truncated || root.expanded
                    width: visible ? implicitWidth : 0
                    anchors { right: corner.left; verticalCenter: parent.verticalCenter }
                    implicitWidth: Theme.s(24); implicitHeight: Theme.s(24)
                    tooltip: root.expanded ? "Show less" : "Show all"
                    Icon { text: root.expanded ? "expand_less" : "expand_more"; size: Theme.s(18); color: Theme.textDim }
                    onClicked: root.expanded = !root.expanded
                }
                // The time, and with the mouse over it the X in the same place: nothing moves
                Item {
                    id: corner
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: Math.max(Theme.s(24), when.implicitWidth); height: Theme.s(24)
                    Label {
                        id: when
                        visible: !hover.hovered
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: Notifs.timeAgo(root.notification, root.now)
                        color: Theme.textDim; font.pixelSize: Theme.s(11)
                    }
                    BarButton {
                        visible: hover.hovered
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        implicitWidth: Theme.s(24); implicitHeight: Theme.s(24)
                        tooltip: root.dismissTip
                        Icon { text: "close"; size: Theme.s(16); color: Theme.textDim }
                        onClicked: root.dismissed()
                    }
                }
            }
            Label {
                id: bodyLabel
                visible: text !== ""
                width: parent.width
                text: root.notification?.body ?? ""
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: root.expanded ? 14 : root.popup ? 3 : 2
                onLinkActivated: link => Qt.openUrlExternally(link)
            }
            Flow {
                id: actionsFlow
                // "default" isn't a button: it's what clicking the notification does (freedesktop spec).
                // Electron apps (Discord) send it with an empty label.
                readonly property var buttons: root.song ? root.songActions : (root.notification?.actions ?? [])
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
                topPadding: Theme.s(8)
                Repeater {
                    model: actionsFlow.buttons
                    delegate: BarButton {
                        id: actionButton
                        required property var modelData
                        required property int index
                        width: actionsFlow.widthFor(index)
                        implicitHeight: Theme.s(30); radius: height / 2
                        baseColor: Theme.layer3
                        padding: actionsFlow.buttonPadding
                        // Emoji-only label (Discord's quick reaction): Qt doesn't fall back to the emoji font for a lone
                        // regional indicator (🇦), so the whole label uses it (fontconfig's "emoji" alias)
                        readonly property bool emojiOnly: /^[\u{1F000}-\u{1FAFF}\u2600-\u27BF\uFE0F\u200D\u20E3\s]+$/u.test(modelData.text)
                        Label {
                            text: actionButton.modelData.copies && copied.running ? "Copied" : actionButton.modelData.text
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
