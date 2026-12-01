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

// [12] one mixer row: icon, app (+ media title), segmented slider, value, mute
Rectangle {
    id: ar
    required property var node
    property bool recording: false
    readonly property var props: node?.properties ?? ({})
    readonly property string iconSrc: {
        for (const k of [props["application.icon-name"], props["application.process.binary"], props["application.name"]?.toLowerCase()]) {
            if (!k) continue;
            const path = Quickshell.iconPath(k, true);
            if (path) return path;
        }
        return "";
    }
    readonly property string name: props["application.name"] || node?.description || node?.nickname || node?.name || "Unknown"
    readonly property string media: props["media.name"] ?? ""
    readonly property bool muted: node?.audio?.muted ?? false
    implicitHeight: 26
    radius: Theme.radius
    color: arHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
    HoverHandler { id: arHover }
    RowLayout {
        anchors { fill: parent; leftMargin: 4; rightMargin: 0 }
        spacing: 7
        Item {
            implicitWidth: 16; implicitHeight: 16
            IconImage {
                anchors.fill: parent
                visible: ar.iconSrc !== ""
                source: ar.iconSrc
            }
            Icon {
                anchors.centerIn: parent
                visible: ar.iconSrc === ""
                text: ar.recording ? String.fromCodePoint(0xF036C) : String.fromCodePoint(0xF0387)
                color: Theme.fgDim
                font.pixelSize: Theme.fontSize
            }
        }
        Label {
            Layout.preferredWidth: 96
            text: ar.name + (ar.media ? `  ${ar.media}` : "")
            color: ar.muted ? Theme.fgDim : Theme.fg
            font.pixelSize: Theme.fontSize - 2
        }
        Tag { visible: ar.recording; text: "REC"; tagColor: Theme.neonCyan }
        SegBar {
            id: arBar
            implicitHeight: 10
            interactive: true
            segments: 12
            value: ar.node?.audio?.volume ?? 0
            fillColor: ar.muted ? Qt.alpha(Theme.fgDim, 0.45) : (ar.recording ? Theme.neonCyan : Theme.accent)
            headHighlight: !ar.muted
            onMoved: v => { if (ar.node?.audio) ar.node.audio.volume = v }
        }
        Label {
            Layout.preferredWidth: 26
            horizontalAlignment: Text.AlignRight
            text: Math.round(arBar.shown * 100)
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
        }
        MuteButton {
            muted: ar.muted
            onClicked: if (ar.node?.audio) ar.node.audio.muted = !ar.node.audio.muted
        }
    }
}
