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
    id: tag
    property string text
    property color tagColor: Theme.fgDim
    implicitWidth: tagLabel.implicitWidth + 12
    implicitHeight: 18
    radius: Theme.radius
    color: Qt.alpha(tagColor, 0.10)
    border.width: 1
    border.color: Qt.alpha(tagColor, 0.55)
    Caption {
        id: tagLabel
        anchors.centerIn: parent
        text: tag.text
        color: tag.tagColor
        font.pixelSize: Theme.fontSize - 4
        font.letterSpacing: 1
    }
}
