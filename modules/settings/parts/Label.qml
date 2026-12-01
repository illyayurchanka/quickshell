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

// ================= UI building blocks (every rounded rect uses Theme.radius) =================
// Inline components can't see this file's ids, so they only use Theme and their properties.
Text {
    color: Theme.fg
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    font.features: { "tnum": 1 }
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
}
