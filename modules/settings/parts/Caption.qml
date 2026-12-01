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

Label {        // uppercase letter-spaced lettering
    color: Theme.fgDim
    font.pixelSize: Theme.fontSize - 2
    font.bold: true
    font.letterSpacing: 1.5
    font.capitalization: Font.AllUppercase
}
