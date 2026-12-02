import QtQuick
import QtQuick.Layouts
import qs.common

// Sidebar view card: optional header (glyph, title, right-side items) over a body.
// The sidebar's glass is the background, so cards draw none of their own.
//  bare:      no hover / highlight tint either (the views in the sidebar's stage)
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
    property bool closable: false
    property bool highlight: false
    property color tint: "transparent"
    signal closeClicked()

    implicitHeight: cardCol.implicitHeight + 2 * padding
    radius: Theme.radius
    color: "transparent"

    // hover / active feedback
    Rectangle {
        anchors.fill: parent
        z: -1
        visible: !card.bare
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
