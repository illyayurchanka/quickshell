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

// small uppercase sub-heading with a trailing hairline
RowLayout {
    id: sub
    property string text
    property color color: Theme.fgDim
    Layout.fillWidth: true
    spacing: 6
    Caption { text: sub.text; color: sub.color }
    Item { Layout.fillWidth: true }
}
