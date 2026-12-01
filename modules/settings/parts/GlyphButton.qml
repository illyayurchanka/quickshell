import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import "../../../assets/ascii-cat.js" as AsciiCat
import qs.common

Rectangle {
    id: gb
    property string icon
    property color iconColor: Theme.fgDim
    property color hoverColor: Theme.accent
    signal clicked()
    implicitWidth: 22
    implicitHeight: 20
    radius: Theme.radius
    color: gbMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
    Icon { anchors.centerIn: parent; text: gb.icon; color: gbMouse.containsMouse ? gb.hoverColor : gb.iconColor; font.pixelSize: Theme.fontSize }
    MouseArea {
        id: gbMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: gb.clicked()
    }
}
