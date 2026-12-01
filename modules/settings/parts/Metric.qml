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

// KEY over value: one cell of the power card's telemetry strip
ColumnLayout {
    id: mt
    property string k
    property string v
    property color vColor: Theme.fg
    Layout.fillWidth: true
    spacing: 0
    Caption { Layout.alignment: Qt.AlignHCenter; text: mt.k; font.pixelSize: Theme.fontSize - 6; opacity: 0.7 }
    Label { Layout.alignment: Qt.AlignHCenter; text: mt.v; color: mt.vColor; font.pixelSize: Theme.fontSize - 1; font.bold: true }
}
