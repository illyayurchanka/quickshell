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

// L-shaped accent lines on the four corners of the parent
Item {
    id: br
    property color color: Theme.accent
    property real len: 18
    property real thick: 2
    Rectangle { width: br.len; height: br.thick; color: br.color }
    Rectangle { width: br.thick; height: br.len; color: br.color }
    Rectangle { x: br.width - br.len; width: br.len; height: br.thick; color: br.color }
    Rectangle { x: br.width - br.thick; width: br.thick; height: br.len; color: br.color }
    Rectangle { y: br.height - br.thick; width: br.len; height: br.thick; color: br.color }
    Rectangle { y: br.height - br.len; width: br.thick; height: br.len; color: br.color }
    Rectangle { x: br.width - br.len; y: br.height - br.thick; width: br.len; height: br.thick; color: br.color }
    Rectangle { x: br.width - br.thick; y: br.height - br.len; width: br.thick; height: br.len; color: br.color }
}
