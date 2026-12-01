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
import "geo3d.js" as Geo

// audio spectrum: cava (assets/cava-raw.conf) as vertical bars rising from the bottom
Item {
    id: md
    required property Item body   // the SettingsBody this sits in
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: 60

    readonly property int barCount: 36
    property var levels: []

    // one ';'-separated frame of 0..100 per line; silent output just idles low
    Process {
        running: md.visible && body.active
        command: ["cava", "-p", Quickshell.shellPath("assets/cava-raw.conf")]
        stdout: SplitParser {
            onRead: line => md.levels = line.split(";").slice(0, md.barCount).map(Number)
        }
        onRunningChanged: if (!running) md.levels = []
    }

    Row {
        id: bars
        anchors.fill: parent
        spacing: 2
        Repeater {
            model: md.barCount
            delegate: Rectangle {
                required property int index
                readonly property real lv: (md.levels[index] ?? 0) / 100
                anchors.bottom: parent.bottom
                width: (bars.width - bars.spacing * (md.barCount - 1)) / md.barCount
                height: Math.max(2, bars.height * 0.95 * lv)
                radius: 1
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.5) }
                    GradientStop { position: 1; color: Qt.alpha(Theme.accent, 0.05) }
                }
            }
        }
    }
}
