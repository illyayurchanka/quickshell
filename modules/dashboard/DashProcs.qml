import QtQuick
import Quickshell
import qs.common

// Placeholder card for real htop: a translucent alacritty window (HtopDock.qml, managed
// by Dashboard.qml) is docked over this card's content area. The card only provides the
// glass frame + header and reports where its content area is.
// (The old Quickshell htop imitation is kept in ~/.cache/qs-dev/DashProcs.qml.imitation-bak.)
DashCard {
    id: root
    title: "htop"
    glyph: Icons.terminal
    padding: 12

    // where HtopDock puts the terminal (the widgets window sits at 0,0 of the layout)
    Binding { target: Globals; property: "htopRect"; value: root.contentRect }

    // shown while the terminal isn't there (closed, starting, or parked in edit mode)
    Text {
        anchors.fill: parent
        visible: !Globals.htopMapped
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.WordWrap
        text: "htop opens when the widgets workspace is shown"
        color: Theme.fgDim
        font.family: Theme.font
        font.pixelSize: 11
    }
}
