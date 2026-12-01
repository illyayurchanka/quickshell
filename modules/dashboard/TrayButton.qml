import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import qs.common

// One system tray item (DashTray.qml, DashStage.qml footer): left click opens its menu
// (or activates it), middle click = secondary activate, hover shows the tooltip.
Rectangle {
    id: trayItem
    required property SystemTrayItem modelData
    property int size: 34
    property bool tipAbove: false       // tooltip above the button (near the bottom edge)
    property bool flat: false           // no resting fill / rim (slim rows)
    readonly property bool hovered: trayArea.containsMouse

    implicitWidth: size
    implicitHeight: size
    radius: Theme.radius
    color: trayArea.containsMouse ? Theme.hover : (flat ? "transparent" : Qt.alpha(Theme.bg, 0.6))
    border.width: flat && !trayArea.containsMouse ? 0 : 1
    border.color: trayArea.containsMouse ? Theme.primary : Theme.outline
    Behavior on color { ColorAnimation { duration: 100 } }

    IconImage {
        anchors.centerIn: parent
        implicitSize: Math.round(trayItem.size * 0.53)
        source: trayItem.modelData.icon
    }
    MouseArea {
        id: trayArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => {
            const it = trayItem.modelData;
            if (mouse.button === Qt.MiddleButton) {
                it.secondaryActivate();
            } else if (it.hasMenu && (mouse.button === Qt.LeftButton || it.onlyMenu)) {
                const p = trayItem.mapToItem(null, 0, trayItem.tipAbove ? 0 : trayItem.height + 4);
                it.display(trayItem.QsWindow.window, p.x, p.y);
            } else {
                // activating usually raises the app's window: get out of the way
                Globals.dashboardRequest("close");
                it.activate();
            }
        }
    }
    Rectangle {   // tooltip
        visible: trayArea.containsMouse && tipText.text !== ""
        z: 10
        anchors.horizontalCenter: parent.horizontalCenter
        y: trayItem.tipAbove ? -height - 4 : trayItem.height + 4
        implicitWidth: tipText.implicitWidth + 12
        implicitHeight: tipText.implicitHeight + 6
        radius: Theme.radius
        color: Theme.bg
        border.width: 1
        border.color: Theme.outline
        Text {
            id: tipText
            anchors.centerIn: parent
            text: trayItem.modelData.tooltipTitle || trayItem.modelData.title || trayItem.modelData.id
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: 11
        }
    }
}
