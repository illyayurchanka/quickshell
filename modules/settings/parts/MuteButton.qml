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

// [M] mute toggle
Rectangle {
    id: mb
    property bool muted: false
    signal clicked()
    implicitWidth: 24
    implicitHeight: 18
    radius: Theme.radius
    color: muted ? Qt.alpha(Theme.neonMagenta, 0.22) : (mbMouse.containsMouse ? Theme.cyberInnerHi : Theme.cyberInner)
    border.width: 1
    border.color: muted ? Qt.alpha(Theme.neonMagenta, 0.7) : (mbMouse.containsMouse ? Theme.cyberEdge : Theme.cyberLine)
    Label {
        anchors.centerIn: parent
        text: "M"
        font.bold: true
        font.pixelSize: Theme.fontSize - 3
        color: mb.muted ? Theme.neonMagenta : Theme.fgDim
    }
    MouseArea {
        id: mbMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: mb.clicked()
    }
}
