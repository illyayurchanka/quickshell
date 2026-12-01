import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.common
import qs.services

// One notification: used by the popup toasts and the dashboard history.
Rectangle {
    id: card

    required property var notif           // Notification (may become null when it closes)
    property real nowMs: Date.now()
    property int bodyLines: 3
    property real progress: -1            // 0..1 remaining popup time, < 0 hides the bar
    property bool raised: false           // toasts: stronger glass + drop shadow

    readonly property bool critical: notif?.urgency === NotificationUrgency.Critical
    readonly property string imageSrc: Notifs.image(notif)
    readonly property string iconSrc: Notifs.appIcon(notif)
    readonly property var actions: Notifs.extraActions(notif)

    signal clicked()
    signal closeClicked()

    implicitHeight: content.implicitHeight + 24
    radius: Theme.radius
    color: "transparent"
    clip: !raised                         // toasts need the shadow outside the card

    Glass {
        anchors.fill: parent
        z: -1
        // toasts: floating glass blurred by Hyprland (qs-toasts layer rule);
        // dashboard history: a lighter inner tile on the DashCard glass
        fill: card.raised ? Theme.glassFillStrong : Theme.glassInner
        tint: hover.hovered ? Theme.glassHover : "transparent"
        edge: card.critical ? Qt.alpha(Theme.error, 0.8) : (card.raised ? Theme.glassEdge : Theme.glassInnerBorder)
        edgeTop: card.critical ? Theme.error : (card.raised ? Theme.glassEdgeTop : Theme.glassEdge)
        sheen: card.raised ? Theme.glassSheen : "transparent"
        shadow: card.raised
    }

    HoverHandler { id: hover }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => m.button === Qt.MiddleButton ? card.closeClicked() : card.clicked()
    }

    RowLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 12

        // image (e.g. avatar / album art) or app icon
        Item {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 36
            implicitHeight: 36

            ClippingRectangle {
                anchors.fill: parent
                radius: Theme.radius
                color: "transparent"
                visible: card.imageSrc !== "" && img.status === Image.Ready
                Image {
                    id: img
                    anchors.fill: parent
                    source: card.imageSrc
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(72, 72)
                    asynchronous: true
                }
            }
            IconImage {
                anchors.fill: parent
                visible: !(card.imageSrc !== "" && img.status === Image.Ready) && card.iconSrc !== ""
                source: card.iconSrc
                implicitSize: 36
            }
            Rectangle {
                anchors.fill: parent
                visible: card.iconSrc === "" && !(card.imageSrc !== "" && img.status === Image.Ready)
                radius: Theme.radius
                color: Theme.hover
                Text {
                    anchors.centerIn: parent
                    text: card.critical ? Icons.alert : Icons.bellOutline
                    color: card.critical ? Theme.error : Theme.primary
                    font.family: Theme.iconFont
                    font.pixelSize: 18
                }
            }
            // small app icon badge when an image is shown
            IconImage {
                visible: card.imageSrc !== "" && img.status === Image.Ready && card.iconSrc !== ""
                anchors { right: parent.right; bottom: parent.bottom; margins: -4 }
                implicitSize: 16
                source: card.iconSrc
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: card.notif?.appName || "Notification"
                    color: card.critical ? Theme.error : Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
                Text {
                    text: Notifs.ago(card.notif, card.nowMs)
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                }
                Text {
                    text: Icons.close
                    color: closeArea.containsMouse ? Theme.fg : Theme.fgDim
                    font.family: Theme.iconFont
                    font.pixelSize: 14
                    MouseArea {
                        id: closeArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.closeClicked()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: card.notif?.summary ?? ""
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 1
                font.bold: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: card.notif?.body ?? ""
                color: Theme.fgDim
                linkColor: Theme.primary
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
                textFormat: Text.StyledText
                wrapMode: Text.Wrap
                maximumLineCount: card.bodyLines
                elide: Text.ElideRight
                onLinkActivated: link => Qt.openUrlExternally(link)
            }

            Flow {
                Layout.fillWidth: true
                Layout.topMargin: 4
                visible: card.actions.length > 0
                spacing: 6
                Repeater {
                    model: card.actions
                    delegate: Rectangle {
                        required property var modelData
                        implicitWidth: actLabel.implicitWidth + 18
                        implicitHeight: 24
                        radius: Theme.radius
                        color: actArea.containsMouse ? Theme.primary : Theme.glassHover
                        border.width: 1
                        border.color: Theme.glassInnerBorder
                        Text {
                            id: actLabel
                            anchors.centerIn: parent
                            text: modelData.text
                            color: actArea.containsMouse ? Theme.bg : Theme.fg
                            font.family: Theme.font
                            font.pixelSize: 11
                        }
                        MouseArea {
                            id: actArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Notifs.hideToast(card.notif.id);
                                modelData.invoke();
                            }
                        }
                    }
                }
            }
        }
    }

    // remaining popup time
    Rectangle {
        visible: card.progress >= 0
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 1; bottomMargin: 1 }
        width: Math.max(0, (parent.width - 2) * card.progress)
        height: 2
        color: card.critical ? Theme.error : Theme.primary
        opacity: 0.8
    }
}
