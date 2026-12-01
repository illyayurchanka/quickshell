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

// [ TEXT ] button; primary = filled neon, danger = magenta on hover
Rectangle {
    id: cb
    property string text
    property bool primary: false
    property bool danger: false
    signal clicked()
    implicitWidth: cbLabel.implicitWidth + 12
    implicitHeight: 18
    radius: Theme.radius
    readonly property color hi: danger ? Theme.neonMagenta : Theme.accent
    color: primary ? (cbMouse.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent)
                   : (cbMouse.containsMouse ? Qt.alpha(hi, 0.16) : Theme.cyberInner)
    border.width: 1
    border.color: primary ? Qt.alpha(Qt.lighter(Theme.accent, 1.25), 0.9) : (cbMouse.containsMouse ? Qt.alpha(hi, 0.6) : Theme.cyberLine)
    Caption {
        id: cbLabel
        anchors.centerIn: parent
        text: cb.text
        font.pixelSize: Theme.fontSize - 4
        font.letterSpacing: 1
        color: cb.primary ? Theme.bg : (cbMouse.containsMouse ? cb.hi : Theme.fg)
    }
    MouseArea {
        id: cbMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: cb.clicked()
    }
}
