import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Stage view: Logseq to-dos of one journal day (LogseqTodo / ~/.local/bin/qs-logseq).
// ‹ › step days, the checkbox toggles Todo <-> Done, the bin (on hover) deletes,
// Enter in the input adds a task. Without a connection it shows how to set one up.
DashCard {
    id: root
    title: "To-do"
    glyph: Icons.todo

    readonly property date day: DashState.parse(LogseqTodo.date)
    readonly property bool isToday: LogseqTodo.date === DashState.iso(new Date())
    readonly property int openCount: LogseqTodo.tasks.filter(t => !t.done).length
    readonly property int doneCount: LogseqTodo.tasks.length - openCount
    readonly property string tokenPath: "~/.config/quickshell/logseq-token"

    component HeaderButton: Rectangle {
        id: hb
        property string glyph
        property string label
        property bool spinning: false
        signal clicked()
        implicitWidth: label === "" ? 24 : hbRow.implicitWidth + 14
        implicitHeight: 24
        radius: Theme.radius
        color: hbArea.containsMouse ? Theme.hover : "transparent"
        border.width: 1
        border.color: hbArea.containsMouse ? Theme.primary : Theme.outline
        Behavior on color { ColorAnimation { duration: 100 } }
        RowLayout {
            id: hbRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                text: hb.glyph
                color: Theme.fgDim
                font.family: Theme.iconFont
                font.pixelSize: 13
                RotationAnimator on rotation {
                    running: hb.spinning
                    from: 0; to: 360
                    duration: 900
                    loops: Animation.Infinite
                    onStopped: parent.rotation = 0
                }
            }
            Text {
                visible: hb.label !== ""
                text: hb.label
                color: Theme.fgDim
                font.family: Theme.font
                font.pixelSize: 11
            }
        }
        MouseArea {
            id: hbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: hb.clicked()
        }
    }

    component PillButton: Rectangle {
        id: pb
        property string label
        signal clicked()
        implicitWidth: pbText.implicitWidth + 24
        implicitHeight: 28
        radius: Theme.radius
        color: pbArea.containsMouse ? Theme.primary : Theme.hover
        Text {
            id: pbText
            anchors.centerIn: parent
            text: pb.label
            color: pbArea.containsMouse ? Theme.bg : Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
        }
        MouseArea {
            id: pbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pb.clicked()
        }
    }

    // a shell command; click copies it (wl-copy)
    component CodeBlock: Rectangle {
        id: cb
        property string code
        property bool copied: false
        Layout.fillWidth: true
        implicitHeight: cbText.implicitHeight + 16
        radius: Theme.radius
        color: cbArea.containsMouse ? Theme.hover : Theme.glassInner
        border.width: 1
        border.color: Theme.glassInnerBorder
        Text {
            id: cbText
            anchors { left: parent.left; right: cbIcon.left; verticalCenter: parent.verticalCenter
                      leftMargin: 10; rightMargin: 8 }
            text: cb.code
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            wrapMode: Text.WrapAnywhere
            textFormat: Text.PlainText
        }
        Text {
            id: cbIcon
            anchors { right: parent.right; top: parent.top; rightMargin: 8; topMargin: 8 }
            text: cb.copied ? Icons.check : Icons.copy
            color: cb.copied ? Theme.accent : (cbArea.containsMouse ? Theme.fg : Theme.fgDim)
            font.family: Theme.iconFont
            font.pixelSize: 13
        }
        Timer { id: copiedReset; interval: 1500; onTriggered: cb.copied = false }
        MouseArea {
            id: cbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                Quickshell.execDetached(["wl-copy", "--", cb.code]);
                cb.copied = true;
                copiedReset.restart();
            }
        }
    }

    component Step: RowLayout {
        id: st
        property string num
        property string text
        Layout.fillWidth: true
        spacing: 8
        Rectangle {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 18
            implicitHeight: 18
            radius: Theme.radius
            color: Theme.primary
            Text {
                anchors.centerIn: parent
                text: st.num
                color: Theme.bg
                font.family: Theme.font
                font.pixelSize: 11
                font.bold: true
            }
        }
        Text {
            Layout.fillWidth: true
            text: st.text
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
        }
    }

    component NavButton: Rectangle {
        id: nb
        property string glyph
        signal clicked()
        implicitWidth: 28
        implicitHeight: 28
        radius: Theme.radius
        color: nbArea.containsMouse ? Theme.hover : "transparent"
        Text {
            anchors.centerIn: parent
            text: nb.glyph
            color: Theme.fg
            font.family: Theme.iconFont
            font.pixelSize: 18
        }
        MouseArea {
            id: nbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: nb.clicked()
        }
    }

    // ---------------------------------------------------------------- header
    header: [
        HeaderButton {
            glyph: Icons.refresh
            spinning: LogseqTodo.loading
            onClicked: { LogseqTodo.reload(); LogseqTodo.loadMonth(LogseqTodo.month, true); }
        },
        HeaderButton {
            glyph: Icons.openInNew
            label: "Logseq"
            onClicked: LogseqTodo.openInLogseq()
        }
    ]

    // ---------------------------------------------------------------- body
    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ---- date + ‹ ›
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            NavButton { glyph: Icons.chevLeft; onClicked: DashState.stepTodo(-1) }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: Qt.formatDate(root.day, "dddd")
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: 22
                    font.bold: true
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: Qt.formatDate(root.day, "d MMMM yyyy")
                          + (LogseqTodo.connected && LogseqTodo.tasks.length > 0
                             ? `  ·  ${root.openCount} open` + (root.doneCount ? ` · ${root.doneCount} done` : "") : "")
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    elide: Text.ElideRight
                }
            }
            Rectangle {
                visible: !root.isToday
                implicitWidth: todayRow.implicitWidth + 16
                implicitHeight: 24
                radius: Theme.radius
                color: todayArea.containsMouse ? Theme.hover : "transparent"
                border.width: 1
                border.color: todayArea.containsMouse ? Theme.primary : Theme.outline
                RowLayout {
                    id: todayRow
                    anchors.centerIn: parent
                    spacing: 5
                    Text {
                        text: Icons.calendarToday
                        color: Theme.fgDim
                        font.family: Theme.iconFont
                        font.pixelSize: 12
                    }
                    Text {
                        text: "Today"
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                }
                MouseArea {
                    id: todayArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: DashState.todoDate = DashState.iso(new Date())
                }
            }
            NavButton { glyph: Icons.chevRight; onClicked: DashState.stepTodo(1) }
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.glassInnerBorder }

        // ---- content
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // tasks
            ListView {
                id: list
                anchors.fill: parent
                visible: LogseqTodo.connected
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: LogseqTodo.tasks

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool done: modelData.done === true
                    readonly property bool doing: modelData.status === "doing" || modelData.status === "in-review"
                    width: list.width
                    implicitHeight: Math.max(36, rowText.implicitHeight + 16)
                    radius: Theme.radius
                    color: rowHover.hovered ? Theme.glassInner : "transparent"
                    opacity: modelData.pending ? 0.6 : 1
                    HoverHandler { id: rowHover }

                    RowLayout {
                        anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                        spacing: 8

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            text: row.done ? Icons.checkboxDone : row.doing ? Icons.checkboxDoing : Icons.checkboxBlank
                            color: row.done ? Theme.accent : row.doing ? Theme.warn
                                 : (boxArea.containsMouse ? Theme.primary : Theme.fgDim)
                            font.family: Theme.iconFont
                            font.pixelSize: 18
                            MouseArea {
                                id: boxArea
                                anchors { fill: parent; margins: -6 }
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: !row.modelData.pending
                                onClicked: LogseqTodo.toggle(row.modelData.uuid)
                            }
                        }
                        Text {
                            id: rowText
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: row.modelData.text
                            color: row.done ? Qt.alpha(Theme.fgDim, 0.7) : Theme.fg
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize
                            font.strikeout: row.done
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 24
                            implicitHeight: 24
                            radius: Theme.radius
                            opacity: rowHover.hovered && !row.modelData.pending ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { NumberAnimation { duration: 100 } }
                            color: delArea.containsMouse ? Qt.alpha(Theme.error, 0.2) : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: Icons.deleteOutline
                                color: delArea.containsMouse ? Theme.error : Theme.fgDim
                                font.family: Theme.iconFont
                                font.pixelSize: 15
                            }
                            MouseArea {
                                id: delArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: LogseqTodo.remove(row.modelData.uuid)
                            }
                        }
                    }
                }
            }

            // nothing planned
            ColumnLayout {
                anchors.centerIn: parent
                visible: LogseqTodo.connected && list.count === 0
                spacing: 6
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Icons.todo
                    color: Theme.outline
                    font.family: Theme.iconFont
                    font.pixelSize: 44
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Nothing planned"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 2
                    font.bold: true
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Add a task below · it goes to " + (LogseqTodo.page || "the journal")
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }
            }

            // first load
            Text {
                anchors.centerIn: parent
                visible: LogseqTodo.status === "loading"
                text: "Loading…"
                color: Theme.fgDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
            }

            // script / API error
            ColumnLayout {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                visible: LogseqTodo.status === "error"
                spacing: 6
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Icons.alert
                    color: Theme.outline
                    font.family: Theme.iconFont
                    font.pixelSize: 44
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Couldn't load the to-dos"
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 2
                    font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: LogseqTodo.error
                    color: Qt.alpha(Theme.error, 0.8)
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                }
                PillButton {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 6
                    label: LogseqTodo.loading ? "Retrying…" : "Retry"
                    onClicked: LogseqTodo.reload()
                }
            }

            // not connected: how to set it up
            Flickable {
                id: setup
                anchors.fill: parent
                visible: LogseqTodo.needsSetup
                clip: true
                contentHeight: setupCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: setupCol
                    width: setup.width
                    spacing: 10

                    RowLayout {
                        spacing: 8
                        Text {
                            text: LogseqTodo.status === "offline" ? Icons.cloudOff : Icons.key
                            color: Theme.primary
                            font.family: Theme.iconFont
                            font.pixelSize: 20
                        }
                        Text {
                            text: LogseqTodo.status === "offline" ? "Logseq isn't reachable"
                                : LogseqTodo.status === "unauthorized" ? "Logseq rejected the token"
                                : "Connect Logseq"
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize + 2
                            font.bold: true
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "To-dos live in your Logseq journal (graph “hi”) and are read and written "
                              + "through Logseq's local HTTP API server, so the desktop app has to be running."
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        wrapMode: Text.Wrap
                    }

                    Step {
                        num: "1"
                        text: "Start Logseq and open the graph you plan in."
                    }
                    Step {
                        num: "2"
                        text: `Settings → Features → turn on <b>HTTP APIs server</b>. In the API server menu `
                              + `that appears in the toolbar, start the server <font color="${Theme.fgDim}">(and enable auto start)</font>.`
                    }
                    Step {
                        num: "3"
                        text: `Same menu → <b>Authorization tokens</b> → add a token.`
                    }
                    Step {
                        num: "4"
                        text: `Save it to <font color="${Theme.accent}">${root.tokenPath}</font>`
                              + `<font color="${Theme.fgDim}"> (replace TOKEN)</font>:`
                    }
                    CodeBlock {
                        Layout.leftMargin: 26
                        code: `printf %s 'TOKEN' > ${root.tokenPath} && chmod 600 ${root.tokenPath}`
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 26
                        text: "or in the keyring:"
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                    }
                    CodeBlock {
                        Layout.leftMargin: 26
                        code: 'secret-tool store --label="qs-logseq" service qs-logseq'
                    }
                    RowLayout {
                        Layout.topMargin: 4
                        spacing: 8
                        PillButton {
                            label: LogseqTodo.loading ? "Checking…" : "Check again"
                            onClicked: LogseqTodo.reload()
                        }
                        PillButton {
                            visible: LogseqTodo.status === "offline"
                            label: "Start Logseq"
                            onClicked: LogseqTodo.startLogseq()
                        }
                    }
                }
            }
        }

        // a change that failed (the list was reloaded)
        Text {
            Layout.fillWidth: true
            visible: LogseqTodo.connected && LogseqTodo.error !== ""
            text: LogseqTodo.error
            color: Qt.alpha(Theme.error, 0.8)
            font.family: Theme.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        // ---- add
        Rectangle {
            Layout.fillWidth: true
            visible: LogseqTodo.connected
            implicitHeight: 40
            radius: Theme.radius
            color: Theme.glassInner
            border.width: 1
            border.color: input.activeFocus ? Qt.alpha(Theme.primary, 0.8) : Theme.glassInnerBorder
            Behavior on border.color { ColorAnimation { duration: 100 } }

            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                spacing: 8
                Text {
                    text: Icons.plus
                    color: input.activeFocus ? Theme.primary : Theme.fgDim
                    font.family: Theme.iconFont
                    font.pixelSize: 16
                }
                TextInput {
                    id: input
                    Layout.fillWidth: true
                    color: Theme.fg
                    selectionColor: Theme.primary
                    selectedTextColor: Theme.bg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                    clip: true
                    Text {
                        anchors.fill: parent
                        visible: input.text === ""
                        text: "Add a task…"
                        color: Qt.alpha(Theme.fgDim, 0.6)
                        font: input.font
                        verticalAlignment: Text.AlignVCenter
                    }
                    onAccepted: if (LogseqTodo.add(text)) text = ""
                    Keys.onEscapePressed: ev => {
                        if (text !== "") text = "";
                        else DashState.close();
                        ev.accepted = true;
                    }
                }
                Text {
                    visible: input.text !== ""
                    text: Icons.enter
                    color: Theme.fgDim
                    font.family: Theme.iconFont
                    font.pixelSize: 14
                }
            }
            MouseArea {
                anchors.fill: parent
                z: -1
                cursorShape: Qt.IBeamCursor
                onClicked: input.forceActiveFocus()
            }
        }
    }
}
