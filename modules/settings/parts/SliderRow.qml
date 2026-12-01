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

// [10] OUT ▕▰▰▰▱▱▏ 59 [M]
RowLayout {
    id: sr
    property string label
    property real value: 0
    property bool muted: false
    property bool canMute: true
    property color fillColor: Theme.accent
    signal moved(real v)
    signal muteClicked()
    Layout.fillWidth: true
    spacing: 8
    Caption { text: sr.label; Layout.preferredWidth: 30; color: sr.muted ? Theme.neonMagenta : Theme.fgDim }
    SegBar {
        id: srBar
        implicitHeight: 13
        interactive: true
        segments: 18
        value: sr.value
        fillColor: sr.muted ? Qt.alpha(Theme.fgDim, 0.45) : sr.fillColor
        headHighlight: !sr.muted
        onMoved: v => sr.moved(v)
    }
    Label {
        Layout.preferredWidth: 26
        horizontalAlignment: Text.AlignRight
        text: Math.round(srBar.shown * 100)
        color: sr.muted ? Theme.fgDim : Theme.fg
        font.bold: true
        font.pixelSize: Theme.fontSize - 1
    }
    MuteButton { opacity: sr.canMute ? 1 : 0; enabled: sr.canMute; muted: sr.muted; onClicked: sr.muteClicked() }
}
