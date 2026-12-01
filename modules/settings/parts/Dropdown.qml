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

// [11] compact dropdown: SINK ▸ device ▾
Item {
    id: dd
    property string label
    property var options: []
    property int currentIndex: -1
    property bool expanded: false
    signal toggle()
    signal picked(int index)
    Layout.fillWidth: true
    implicitHeight: 22
    z: expanded ? 50 : 0
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: ddMouse.containsMouse ? Theme.cyberInnerHi : Theme.cyberInner
        border.width: 1
        border.color: dd.expanded ? Qt.alpha(Theme.accent, 0.65) : (ddMouse.containsMouse ? Theme.cyberEdge : Theme.cyberLine)
        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
            spacing: 6
            Caption { text: dd.label; color: Theme.accent; Layout.preferredWidth: 30 }
            Label { text: "▸"; color: Theme.fgDim; font.pixelSize: Theme.fontSize - 2 }
            Label {
                Layout.fillWidth: true
                text: dd.options[dd.currentIndex] ?? "NONE"
                font.pixelSize: Theme.fontSize - 1
            }
            Label { text: dd.expanded ? "▴" : "▾"; color: Theme.accent; font.pixelSize: Theme.fontSize - 1 }
        }
        MouseArea {
            id: ddMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: dd.toggle()
        }
    }
    Rectangle {   // option list, drawn over the siblings below
        visible: dd.expanded
        y: dd.height + 2
        width: dd.width
        height: ddCol.implicitHeight + 6
        radius: Theme.radius
        color: Qt.rgba(0.07, 0.063, 0.115, 0.96)
        border.width: 1
        border.color: Qt.alpha(Theme.accent, 0.50)
        MouseArea { anchors.fill: parent }   // swallow
        Column {
            id: ddCol
            x: 3; y: 3
            width: parent.width - 6
            Repeater {
                model: dd.options
                delegate: Rectangle {
                    id: opt
                    required property var modelData
                    required property int index
                    readonly property bool current: index === dd.currentIndex
                    width: ddCol.width
                    height: 22
                    radius: Theme.radius
                    color: optMouse.containsMouse ? Qt.alpha(Theme.accent, 0.14) : "transparent"
                    Label {
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        text: (opt.current ? "▸ " : "  ") + opt.modelData
                        color: opt.current ? Theme.accent : Theme.fg
                        font.pixelSize: Theme.fontSize - 1
                    }
                    MouseArea {
                        id: optMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dd.picked(opt.index)
                    }
                }
            }
        }
    }
}
