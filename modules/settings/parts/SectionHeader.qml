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

// [5] [9] [13]: "◢ AUDIO.MATRIX"
RowLayout {
    id: sh
    property string mark
    property bool markIsIcon: false
    property string title
    property string code
    Layout.fillWidth: true
    spacing: 7
    Label { text: sh.mark; color: Theme.accent; font.pixelSize: Theme.fontSize + 2; font.family: sh.markIsIcon ? Theme.iconFont : Theme.font }
    Label { text: sh.title; color: Theme.fg; font.bold: true; font.letterSpacing: 1.8; font.pixelSize: Theme.fontSize - 1 }
    Item { Layout.fillWidth: true }
}
