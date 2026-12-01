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

// 4 rising bars
Item {
    id: sig
    property real strength: 0
    property color color: Theme.accent
    readonly property int level: Math.max(1, Math.min(4, Math.round(strength * 4)))
    implicitWidth: 15
    implicitHeight: 12
    Repeater {
        model: 4
        delegate: Rectangle {
            required property int index
            x: index * 4
            width: 3
            height: 3 + index * 3
            y: sig.height - height
            radius: Theme.radius
            color: index < sig.level ? sig.color : Theme.cyberSegOff
        }
    }
}
