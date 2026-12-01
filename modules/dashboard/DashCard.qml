import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import qs.common

// Dashboard card: "liquid glass" tile (see Glass.qml) with an optional header (glyph,
// title, right-side items). The widgets window is a normal toplevel that paints the
// wallpaper itself, so Hyprland can't blur behind the cards; instead each card shows a
// blurred copy of the wallpaper, aligned to where the card sits in the window.
//  bare:      no glass of its own (the card sits inside another glass panel, e.g. the stage)
//  closable:  a close button at the end of the header (emits closeClicked)
//  highlight: accent rim + tint (e.g. the minimal card whose view is open in the stage)
//  tint:      extra overlay colour (e.g. hover)
Rectangle {
    id: card
    property string title: ""
    property string glyph: ""
    property int padding: 16
    default property alias content: body.data
    property alias header: headerExtra.data
    property alias background: bgLayer.data
    property bool bare: false
    // own glass: off when bare, and in the unified dashboard (DashGrid draws one shared block);
    // the shared block itself sets glass: true
    property bool glass: !bare && !Globals.dashUnified
    property bool closable: false
    property bool highlight: false
    property color tint: "transparent"
    signal closeClicked()

    implicitHeight: cardCol.implicitHeight + 2 * padding
    radius: Theme.radius
    color: "transparent"

    // card position in the window: walks the parent chain so the binding re-evaluates
    // when the card (or a container) moves, e.g. in the layout editor
    readonly property point winPos: {
        let x = 0, y = 0;
        for (let p = card; p; p = p.parent) { x += p.x; y += p.y; }
        return Qt.point(x, y);
    }
    // the content area (below the header) in window coordinates. Size from the card's
    // own geometry, not body.width/height: those are set by the layout's polish pass,
    // which doesn't run while the window is off screen. body.y (header height) is fixed.
    readonly property rect contentRect: Qt.rect(winPos.x + padding, winPos.y + padding + body.y,
                                                width - 2 * padding, height - 2 * padding - body.y)

    Glass {
        anchors.fill: parent
        z: -1
        visible: card.glass
        fill: Qt.alpha(Theme.bg, 0.62)   // darker than the layer glass: dense text inside
        shadowBlur: 16
        tint: card.highlight ? Qt.alpha(Theme.primary, 0.16) : card.tint
        edge: card.highlight ? Qt.alpha(Theme.primary, 0.85) : Theme.glassEdge

        // blurred wallpaper: decoded at 1/8 size (shared pixmap cache across cards), blurred
        // once at that size, then scaled up 8x; MultiEffect output is cached until the
        // source changes, so moving cards only re-composites
        backdrop: ClippingRectangle {
            anchors.fill: parent
            radius: Theme.radius
            color: "transparent"
            Item {
                readonly property int down: 8
                x: -card.winPos.x
                y: -card.winPos.y
                width: Math.ceil((card.Window.width || 1440) / down)
                height: Math.ceil((card.Window.height || 960) / down)
                scale: down
                transformOrigin: Item.TopLeft
                Image {
                    id: wallSrc
                    anchors.fill: parent
                    source: Theme.wallpaper
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(parent.width, parent.height)
                    asynchronous: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: wallSrc
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 12
                    saturation: 0.15
                }
            }
        }
    }

    // unified dashboard: no glass of its own, but keep hover / active feedback
    Rectangle {
        anchors.fill: parent
        z: -1
        visible: !card.glass && !card.bare
        color: card.highlight ? Qt.alpha(Theme.primary, 0.08) : card.tint
        Behavior on color { ColorAnimation { duration: 120 } }
        Rectangle {   // active marker: a short accent bar on the left edge
            visible: card.highlight
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: 2; height: Math.min(parent.height - 24, 48)
            color: Theme.primary
        }
    }

    // swallow clicks so they don't reach the "click empty space to close" area
    MouseArea { anchors.fill: parent }

    Item { id: bgLayer; anchors.fill: parent }

    ColumnLayout {
        id: cardCol
        anchors { fill: parent; margins: card.padding }
        spacing: 12

        RowLayout {
            visible: card.title !== ""
            Layout.fillWidth: true
            spacing: 8
            Text {
                visible: card.glyph !== ""
                text: card.glyph
                color: Theme.primary
                font.family: Theme.iconFont
                font.pixelSize: Theme.fontSize + 1
            }
            Text {
                text: card.title.toUpperCase()
                color: Theme.fgDim
                font.family: Theme.font
                font.pixelSize: 11
                font.bold: true
                font.letterSpacing: 1.5
            }
            Item { Layout.fillWidth: true }
            RowLayout { id: headerExtra; spacing: 6 }
            Rectangle {
                visible: card.closable
                implicitWidth: 24
                implicitHeight: 24
                radius: Theme.radius
                color: closeArea.containsMouse ? Theme.hover : "transparent"
                border.width: 1
                border.color: closeArea.containsMouse ? Theme.primary : Theme.outline
                Behavior on color { ColorAnimation { duration: 100 } }
                Text {
                    anchors.centerIn: parent
                    text: Icons.close
                    color: closeArea.containsMouse ? Theme.fg : Theme.fgDim
                    font.family: Theme.iconFont
                    font.pixelSize: 14
                }
                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.closeClicked()
                }
            }
        }

        Item {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: children.length > 0 ? children[0].implicitHeight : 0
        }
    }
}
