import QtQuick
import QtQuick.Layouts
import qs.common

// Minimal card for the left column: glyph + title, one big number, at most one dimmed line
// (latest item). Clicking it opens `mode`'s full view in the stage (DashStage.qml);
// clicking again closes it. Highlighted while its view is open.
DashCard {
    id: mini
    property string mode
    property string number: "0"
    property string caption: ""         // after the number, e.g. "unread"
    property string line: ""            // latest item, dimmed
    property bool muted: false          // number dimmed (zero / nothing yet)
    property bool pulse: false          // small live dot next to the number
    readonly property bool active: DashState.mode === mode

    highlight: active
    tint: clickArea.containsMouse && !active ? Qt.alpha(Theme.fg, 0.04) : "transparent"

    header: Text {
        text: mini.active ? Icons.close : Icons.chevRight
        color: mini.active ? Theme.primary : (clickArea.containsMouse ? Theme.fg : Qt.alpha(Theme.fgDim, 0.6))
        font.family: Theme.iconFont
        font.pixelSize: 15
    }

    // the whole card is the button
    background: MouseArea {
        id: clickArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: DashState.toggle(mini.mode)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: mini.number
                color: mini.muted ? Qt.alpha(Theme.fgDim, 0.55) : Theme.fg
                font.family: Theme.font
                font.pixelSize: Math.max(32, Math.min(64, mini.height * 0.22))
                font.bold: true
                font.letterSpacing: -1
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 8
                spacing: 4
                Rectangle {
                    visible: mini.pulse
                    implicitWidth: 8
                    implicitHeight: 8
                    radius: Theme.radius
                    color: Theme.accent
                    SequentialAnimation on opacity {
                        running: mini.pulse && Globals.widgetsVisible
                        loops: Animation.Infinite
                        alwaysRunToEnd: true
                        NumberAnimation { to: 0.3; duration: 900; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                    }
                }
                Text {
                    text: mini.caption
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                }
            }
            Item { Layout.fillWidth: true }
        }

        Text {
            Layout.fillWidth: true
            visible: mini.line !== ""
            text: mini.line
            color: Qt.alpha(Theme.fgDim, 0.75)
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: Text.PlainText
        }
    }
}
