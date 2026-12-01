import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.services

// Notification popups, top right of the focused screen (hidden while the dashboard is open).
Scope {
    PanelWindow {
        id: win
        visible: Notifs.toastModel.count > 0 && !Globals.dashboardOpen
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        anchors { top: true; right: true }
        // the surface is padded around the cards so their drop shadows aren't cut off;
        // the cards stay where they were (barHeight + 6 from the top, 8 from the right)
        readonly property int pad: 12
        margins { top: Theme.barHeight + 6 - pad; right: 0 }
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: 380 + pad + 8
        // contentItem.childrenRect tracks the cards' real heights; contentHeight goes stale
        // when a card grows after creation (wrapped body text, action buttons)
        implicitHeight: Math.max(1, list.contentItem.childrenRect.height + 2 * pad + 4)
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-toasts"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        HoverHandler { onHoveredChanged: Notifs.toastsHovered = hovered }

        ListView {
            id: list
            anchors { fill: parent; margins: win.pad; rightMargin: 8 }
            interactive: false
            spacing: 8
            model: Notifs.toastModel

            add: Transition {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160 }
                NumberAnimation { property: "x"; from: 40; to: 0; duration: 220; easing.type: Easing.OutCubic }
            }
            remove: Transition {
                NumberAnimation { property: "opacity"; to: 0; duration: 140 }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: 180; easing.type: Easing.OutCubic }
            }

            delegate: NotifCard {
                required property int nid
                required property real until
                required property real total
                width: list.width
                notif: Notifs.byId(nid)
                raised: true
                bodyLines: 3
                nowMs: Notifs.now
                progress: Math.max(0, Math.min(1, (until - Notifs.now) / total))
                onClicked: Notifs.activate(notif)
                onCloseClicked: Notifs.hideToast(nid)
            }
        }
    }
}
