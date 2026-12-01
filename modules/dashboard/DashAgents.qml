import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Running Claude Code sessions (AgentsFeed / `qs-agents`, read-only) with their
// working/idle state; click a row to focus the terminal it runs in. Full view: a grid
// card or inside the stage.
DashCard {
    id: root
    title: "Agents"
    glyph: Icons.robot

    // data + polling live in the AgentsFeed singleton (shared with DashMiniAgents.qml)
    readonly property var agents: AgentsFeed.agents
    readonly property var byId: AgentsFeed.byId
    function focusAgent(pid) { AgentsFeed.focusAgent(pid) }
    function elapsed(sinceSec) { return AgentsFeed.elapsed(sinceSec) }
    function stateColor(state) { return AgentsFeed.stateColor(state) }

    header: Text {
        visible: root.agents.length > 0
        text: AgentsFeed.summary
        color: Theme.fgDim
        font.family: Theme.font
        font.pixelSize: 11
    }

    Item {
        anchors.fill: parent
        implicitHeight: list.count > 0 ? list.contentHeight : empty.implicitHeight + 16

        ListView {
            id: list
            anchors.fill: parent
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            // keyed by session id so rows (and their pulse) survive each poll
            model: ScriptModel { values: root.agents.map(a => a.sessionId) }

            delegate: Rectangle {
                id: row
                required property string modelData
                readonly property var agent: root.byId[modelData] ?? {}
                readonly property bool busy: agent.state === "busy"
                readonly property string dir: {
                    const c = agent.cwd ?? "";
                    return c === "~" ? "~" : c.split("/").filter(p => p !== "").pop() ?? "/";
                }

                width: ListView.view.width
                implicitHeight: rowLayout.implicitHeight + 16
                radius: Theme.radius
                color: rowArea.containsMouse ? Theme.hover : Qt.alpha(Theme.bg, 0.6)
                border.width: 1
                border.color: rowArea.containsMouse ? Theme.primary : Theme.outline
                Behavior on color { ColorAnimation { duration: 100 } }

                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.focusAgent(row.agent.pid)
                }

                RowLayout {
                    id: rowLayout
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 }
                    spacing: 8

                    Rectangle {
                        id: dot
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: Theme.radius
                        color: root.stateColor(row.agent.state)
                        SequentialAnimation on opacity {
                            running: row.busy && Globals.widgetsVisible
                            loops: Animation.Infinite
                            alwaysRunToEnd: true
                            NumberAnimation { to: 0.3; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }
                    Text {
                        text: row.agent.name ?? ""
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        elide: Text.ElideRight
                        Layout.maximumWidth: rowLayout.width * 0.45
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.dir
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        elide: Text.ElideMiddle
                    }
                    Rectangle {
                        visible: (row.agent.subagentsActive ?? 0) > 0
                        implicitWidth: subText.implicitWidth + 10
                        implicitHeight: 18
                        radius: Theme.radius
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.primary
                        Text {
                            id: subText
                            anchors.centerIn: parent
                            text: "+" + row.agent.subagentsActive
                                  + (row.agent.subagentsActive === 1 ? " subagent" : " subagents")
                            color: Theme.primary
                            font.family: Theme.font
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    Text {
                        text: root.elapsed(row.agent.since ?? 0)
                        color: row.busy ? Theme.accent : Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: 11
                        horizontalAlignment: Text.AlignRight
                        Layout.minimumWidth: 28
                    }
                }
            }
        }

        // empty state
        ColumnLayout {
            id: empty
            anchors.centerIn: parent
            visible: list.count === 0
            spacing: 6
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Icons.robotOutline
                color: Theme.outline
                font.family: Theme.iconFont
                font.pixelSize: 32
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "No agents running"
                color: Theme.fgDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
            }
        }
    }
}
