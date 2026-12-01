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

// [17] list row: signal bars or glyph, name, tags, trailing actions
Rectangle {
    id: nr
    property string icon
    property real strength: -1           // >= 0: draw signal bars instead of the glyph
    property string title
    property var tags: []                // [{ t: "LINK", c: color }]
    property bool leadSlot: false        // reserve a fixed column left of the title for `lead`
    property var lead: null              // { t: "LOCK", c: color } shown in that column
    property bool highlighted: false
    property real tailWidth: 0           // > 0: fixed column for tags + trailing buttons, right-aligned
    default property alias trailing: nrTrail.data
    signal clicked()
    implicitHeight: 26
    radius: Theme.radius
    color: nrMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : (highlighted ? Qt.alpha(Theme.accent, 0.10) : "transparent")
    MouseArea {
        id: nrMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: nr.clicked()
    }
    Rectangle {
        visible: nr.highlighted
        anchors.verticalCenter: parent.verticalCenter
        width: 2; height: parent.height - 8
        color: Theme.accent
    }
    RowLayout {
        anchors { fill: parent; leftMargin: 8; rightMargin: 3 }
        spacing: 7
        Item {
            implicitWidth: 16; implicitHeight: 14
            SignalBars {
                anchors.centerIn: parent
                visible: nr.strength >= 0
                strength: nr.strength
                color: nr.highlighted ? Theme.accent : Theme.fg
            }
            Icon {
                anchors.centerIn: parent
                visible: nr.strength < 0
                text: nr.icon
                color: nr.highlighted ? Theme.accent : Theme.fgDim
                font.pixelSize: Theme.fontSize
            }
        }
        Item {   // fixed-width security column so LOCK/ENT line up across rows
            visible: nr.leadSlot
            implicitWidth: leadProbe.implicitWidth
            implicitHeight: leadProbe.implicitHeight
            Tag { id: leadProbe; visible: false; text: "LOCK" }
            Tag {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                visible: nr.lead !== null
                text: nr.lead?.t ?? ""
                tagColor: nr.lead?.c ?? Theme.fgDim
            }
        }
        Label {
            Layout.fillWidth: true
            text: nr.title
            color: nr.highlighted ? Theme.fg : Qt.alpha(Theme.fg, 0.85)
            font.bold: nr.highlighted
            font.pixelSize: Theme.fontSize - 1
        }
        RowLayout {   // tags + trailing buttons, flush right (fixed width when tailWidth is set)
            spacing: 4   // same gap as inside nrTrail, so a tag and a button line up before the trash
            Layout.fillWidth: false   // the spacer below must not make the column greedy
            Layout.preferredWidth: nr.tailWidth > 0 ? nr.tailWidth : implicitWidth
            Layout.minimumWidth: Layout.preferredWidth
            Layout.maximumWidth: Layout.preferredWidth
            Item { Layout.fillWidth: true; visible: nr.tailWidth > 0 }   // push contents right
            Repeater {
                model: nr.tags
                delegate: Tag {
                    required property var modelData
                    text: modelData.t
                    tagColor: modelData.c
                }
            }
            RowLayout { id: nrTrail; spacing: 4 }
        }
    }
}
