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

// [14-16] connectivity tile: label + power toggle, status dot + status text
Rectangle {
    id: tl
    property string label
    property string status
    property color dotColor: Theme.fgDim
    property bool on: false
    property bool selected: false
    property bool toggleEnabled: true
    signal clicked()
    signal toggled()
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 48
    radius: Theme.radius
    color: selected ? Qt.alpha(Theme.accent, 0.13) : (tlMouse.containsMouse ? Theme.cyberInnerHi : Theme.cyberInner)
    border.width: 1
    border.color: selected ? Qt.alpha(Theme.accent, 0.65) : Theme.cyberLine
    MouseArea {
        id: tlMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tl.clicked()
    }
    Caption {
        anchors { left: parent.left; top: parent.top; leftMargin: 8; topMargin: 6 }
        text: tl.label
        color: tl.selected ? Theme.accent : Theme.fg
    }
    Rectangle {   // power toggle
        id: pwr
        anchors { right: parent.right; top: parent.top; margins: 4 }
        width: 20; height: 18
        radius: Theme.radius
        opacity: tl.toggleEnabled ? 1 : 0.35
        color: pwrMouse.containsMouse ? Qt.alpha(Theme.accent, 0.16) : "transparent"
        Icon {
            anchors.centerIn: parent
            text: String.fromCodePoint(0xF0425)
            color: tl.on ? Theme.accent : Theme.fgDim
            font.pixelSize: Theme.fontSize
        }
        MouseArea {
            id: pwrMouse
            anchors.fill: parent
            enabled: tl.toggleEnabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tl.toggled()
        }
    }
    RowLayout {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8; rightMargin: 6; bottomMargin: 6 }
        spacing: 5
        Rectangle { implicitWidth: 6; implicitHeight: 6; radius: Theme.radius; color: tl.dotColor }
        Label {
            Layout.fillWidth: true
            text: tl.status
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
