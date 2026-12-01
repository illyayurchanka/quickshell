import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import "../../assets/ascii-girl.js" as AsciiGirl
import qs.common

// Centre "stage" of the widgets workspace: one big glass panel whose content follows
// DashState.mode, with a quick crossfade between modes:
//   idle            the animated ASCII "smily girl" (assets/ascii-girl.js), floating on the glass
//   todo            Logseq to-dos of DashState.todoDate (DashTodo.qml)
//   gmail / agents / notifications   the full widget views (DashGmail / DashAgents /
//                   DashNotifications), without their own glass
// Every view but idle has a close button (back to idle; Escape does the same, see
// DashGrid). The footer is a slim row with the tray icons and the volume.
DashCard {
    id: root
    padding: 0

    readonly property var views: ({
        todo: "DashTodo.qml",
        gmail: "DashGmail.qml",
        agents: "DashAgents.qml",
        notifications: "DashNotifications.qml"
    })

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---------------------------------------------------------------- views
        Item {
            id: viewArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            Repeater {
                model: DashState.modes
                delegate: Item {
                    id: view
                    required property string modelData
                    readonly property bool current: DashState.mode === modelData
                    anchors.fill: parent
                    opacity: current ? 1 : 0
                    scale: current ? 1 : 0.985
                    visible: opacity > 0
                    enabled: current
                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    Loader {
                        anchors.fill: parent
                        // kept while fading out, dropped once invisible
                        active: view.modelData === "idle" && (view.current || view.visible)
                        sourceComponent: idleView
                    }
                    Loader {
                        id: loader
                        anchors.fill: parent
                        active: view.modelData !== "idle" && (view.current || view.visible)
                        source: view.modelData !== "idle" ? Qt.resolvedUrl(root.views[view.modelData]) : ""
                        // the stage is the glass: the views go without their own
                        onLoaded: { item.bare = true; item.closable = true; }
                    }
                    Connections {
                        target: loader.item
                        ignoreUnknownSignals: true
                        function onCloseClicked() { DashState.close() }
                    }
                }
            }

            Component {
                id: idleView
                Item {
                    id: idle
                    // animated ASCII art straight on the glass, sized to fit the stage
                    property int frame: 0
                    // vertical squash of the glyph grid (0.80 = terminal-true proportions)
                    readonly property real lineH: 0.62
                    readonly property real fill: 0.86   // share of the stage the art may cover
                    TextMetrics { id: girlM; font.family: Theme.font; font.pixelSize: 100; text: "X" }
                    readonly property real glyphEm: Math.max(0.1, girlM.advanceWidth / 100)
                    readonly property real artSize: Math.max(1, Math.min(width / (AsciiGirl.cols * glyphEm),
                                                                         height / (AsciiGirl.rows * lineH)) * fill)
                    Text {
                        anchors.fill: parent
                        text: AsciiGirl.frames[idle.frame % AsciiGirl.frames.length]
                        color: Qt.alpha(Theme.accent, 0.85)
                        font.family: Theme.font
                        font.pixelSize: idle.artSize
                        lineHeight: idle.lineH
                        lineHeightMode: Text.ProportionalHeight
                        wrapMode: Text.NoWrap
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    Timer {
                        interval: AsciiGirl.delay
                        repeat: true
                        running: Globals.dashboardOpen && DashState.mode === "idle"
                        onTriggered: idle.frame++
                    }
                }
            }
        }

        // ---------------------------------------------------------------- footer
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            implicitHeight: 1
            color: Theme.glassInnerBorder
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 12
            implicitHeight: 40
            spacing: 2

            Repeater {
                model: SystemTray.items
                delegate: TrayButton {
                    size: 28
                    flat: true
                    tipAbove: true
                }
            }
            Text {
                visible: SystemTray.items.values.length === 0
                Layout.leftMargin: 4
                text: "No tray items"
                color: Qt.alpha(Theme.fgDim, 0.6)
                font.family: Theme.font
                font.pixelSize: 11
            }
            Item { Layout.fillWidth: true }

            // volume: click mutes, wheel changes
            Rectangle {
                visible: root.sink?.audio != null
                implicitWidth: volRow.implicitWidth + 14
                implicitHeight: 26
                radius: Theme.radius
                color: volArea.containsMouse ? Theme.hover : "transparent"
                Behavior on color { ColorAnimation { duration: 100 } }
                RowLayout {
                    id: volRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        text: root.sink?.audio?.muted ? Icons.volumeMute : Icons.volume
                        color: root.sink?.audio?.muted ? Theme.fgDim : Theme.primary
                        font.family: Theme.iconFont
                        font.pixelSize: 15
                    }
                    Text {
                        text: Math.round((root.sink?.audio?.volume ?? 0) * 100) + "%"
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                }
                MouseArea {
                    id: volArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
                    onWheel: w => {
                        const a = root.sink?.audio;
                        if (a) a.volume = Math.max(0, Math.min(1, a.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)));
                    }
                }
            }
        }
    }
}
