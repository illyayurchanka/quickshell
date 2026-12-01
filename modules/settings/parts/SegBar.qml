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

// segmented bar; with `interactive` it is a slider (drag + wheel)
Item {
    id: sb
    property real value: 0
    property int segments: 16              // unused: tick count follows the width
    property real tickW: 2
    property real gap: 2
    readonly property int count: Math.max(1, Math.floor((width + gap) / (tickW + gap)))
    property color fillColor: Theme.accent
    property bool headHighlight: true      // brightest segment at the tip
    property bool interactive: false
    property real dragValue: 0
    readonly property real shown: sbMouse.pressed ? dragValue : Math.max(0, Math.min(1, value))
    readonly property int lit: Math.round(shown * count)
    signal moved(real v)
    Layout.fillWidth: true
    implicitHeight: 12
    // many thin vertical lines: green = lit, grey = off
    Repeater {
        model: sb.count
        delegate: Rectangle {
            required property int index
            x: index * (sb.tickW + sb.gap)
            width: sb.tickW
            height: sb.height
            color: index >= sb.lit ? Theme.cyberSegOff
                 : (sb.headHighlight && index === sb.lit - 1) ? Qt.lighter(sb.fillColor, 1.35)
                 : sb.fillColor
        }
    }
    MouseArea {
        id: sbMouse
        anchors.fill: parent
        enabled: sb.interactive
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function setFrom(mx) {
            sb.dragValue = Math.max(0, Math.min(1, mx / width));
            sb.moved(sb.dragValue);
        }
        onPressed: m => setFrom(m.x)
        onPositionChanged: m => setFrom(m.x)
        onWheel: w => sb.moved(Math.max(0, Math.min(1, sb.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
