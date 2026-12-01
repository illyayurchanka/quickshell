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

// Title with chromatic (magenta / cyan) ghosts; `amount` widens them during the glitch
Item {
    id: gt
    property string text
    property real amount: 0
    property int pixelSize: Theme.fontSize + 2
    implicitWidth: gtMain.implicitWidth
    implicitHeight: gtMain.implicitHeight
    Label { x: -1 - gt.amount * 3; text: gt.text; color: Theme.neonMagenta; opacity: 0.30; font.pixelSize: gt.pixelSize; font.bold: true; font.letterSpacing: 1.5 }
    Label { x: 1 + gt.amount * 2; y: gt.amount * 1.5; text: gt.text; color: Theme.neonCyan; opacity: 0.26; font.pixelSize: gt.pixelSize; font.bold: true; font.letterSpacing: 1.5 }
    Label { id: gtMain; text: gt.text; color: Theme.fg; font.pixelSize: gt.pixelSize; font.bold: true; font.letterSpacing: 1.5 }
}
