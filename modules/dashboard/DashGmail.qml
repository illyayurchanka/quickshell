import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Unread Gmail (INBOX), full view: list, inbox zero, errors and the setup guide. The data
// comes from the GmailFeed singleton (~/.local/bin/qs-gmail, IMAP, read-only; polling and
// credentials are described there). Shown as a grid card or inside the stage.
DashCard {
    id: root
    title: "Gmail"
    glyph: Icons.gmail

    // fetch state lives in the GmailFeed singleton (shared with DashMiniGmail.qml)
    // the selected account's inbox (several accounts: chosen with the chips above the list)
    readonly property string account: GmailFeed.current
    readonly property string inboxUrl: GmailFeed.currentInboxUrl
    readonly property string appPasswordUrl: "https://myaccount.google.com/apppasswords"
    readonly property color errorDim: Qt.alpha(Theme.error, 0.8)

    readonly property bool loaded: GmailFeed.loaded
    readonly property int unread: GmailFeed.currentUnread
    readonly property var messages: GmailFeed.currentMessages
    readonly property string error: GmailFeed.error
    readonly property bool needsSetup: GmailFeed.needsSetup
    readonly property bool busy: GmailFeed.busy
    property real nowMs: Date.now()

    function refresh() { GmailFeed.refresh() }
    // reopening Gmail starts at the list again
    Component.onDestruction: GmailFeed.closeMessage()

    function open(url) {
        Quickshell.execDetached(["xdg-open", url]);
        // jump to the browser window's workspace (not back to the one we came from);
        // no browser window yet: just leave the widgets workspace, it opens a new one there
        const ok = GmailFeed.browserEntry !== "" && AppFocus.focusApp(
            { desktopEntry: GmailFeed.browserEntry },
            found => { if (!found) Globals.dashboardRequest("close"); });
        if (!ok) Globals.dashboardRequest("close");
    }

    readonly property var dayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                                       "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    function ago(iso, now) {
        const t = Date.parse(iso);
        if (isNaN(t)) return "";
        const s = Math.max(0, (now - t) / 1000);
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        const d = new Date(t);
        if (s < 6 * 86400) return dayNames[d.getDay()];
        const md = monthNames[d.getMonth()] + " " + d.getDate();
        return d.getFullYear() === new Date(now).getFullYear() ? md : md + " " + d.getFullYear();
    }

    // keeps the relative times fresh
    Timer {
        interval: 30000
        repeat: true
        running: Globals.widgetsVisible
        triggeredOnStart: true
        onTriggered: root.nowMs = Date.now()
    }

    // ---------------------------------------------------------------- components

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
        border.color: Theme.outline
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

    // a shell command / file snippet; click copies it (wl-copy)
    component CodeBlock: Rectangle {
        id: cb
        property string code
        property bool copied: false
        Layout.fillWidth: true
        implicitHeight: cbText.implicitHeight + 16
        radius: Theme.radius
        color: cbArea.containsMouse ? Theme.hover : Theme.bg
        border.width: 1
        border.color: Theme.outline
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
            linkColor: Theme.primary
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            onLinkActivated: link => root.open(link)
            HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
        }
    }

    // ---------------------------------------------------------------- header

    header: [
        Rectangle {
            visible: root.unread > 0
            Layout.rightMargin: 2
            implicitWidth: Math.max(20, badgeText.implicitWidth + 10)
            implicitHeight: 18
            radius: Theme.radius
            color: Theme.accent
            Text {
                id: badgeText
                anchors.centerIn: parent
                text: root.unread > 999 ? "999+" : root.unread
                color: Theme.bg
                font.family: Theme.font
                font.pixelSize: 11
                font.bold: true
            }
        },
        HeaderButton {
            glyph: Icons.refresh
            spinning: root.busy
            onClicked: root.refresh()
        },
        HeaderButton {
            glyph: Icons.openInNew
            label: "Open"
            onClicked: root.open(root.inboxUrl)
        }
    ]

    // ---------------------------------------------------------------- body

    Item {
        anchors.fill: parent
        implicitHeight: 320

        // ---- unread list
        ListView {
            id: list
            anchors.fill: parent
            visible: root.loaded && !root.needsSetup && GmailFeed.reading === null
            clip: true
            spacing: 6
            model: root.messages
            boundsBehavior: Flickable.StopAtBounds

            // per-account unread chips (several accounts), then the last fetch error if any
            header: Column {
                width: list.width
                spacing: 0
                Flow {
                    width: parent.width
                    visible: GmailFeed.multi
                    spacing: 6
                    bottomPadding: 8
                    Repeater {
                        model: GmailFeed.accounts
                        delegate: Rectangle {
                            id: acct
                            required property var modelData
                            implicitWidth: acctRow.implicitWidth + 16
                            implicitHeight: 24
                            radius: Theme.radius
                            readonly property bool picked: modelData.account === GmailFeed.current
                            color: picked ? Qt.alpha(Theme.primary, 0.18) : (acctArea.containsMouse ? Theme.hover : Theme.bgAlt)
                            border.width: 1
                            border.color: !modelData.ok ? root.errorDim : picked ? Theme.primary : Qt.alpha(Theme.outline, 0.7)
                            RowLayout {
                                id: acctRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: acct.modelData.account
                                    color: acct.modelData.ok ? Theme.fg : root.errorDim
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                }
                                Text {
                                    text: !acct.modelData.ok ? "!" : ((n => n > 999 ? "999+" : String(n))(GmailFeed.catUnread(acct.modelData, GmailFeed.category)))
                                    color: acct.modelData.ok ? Theme.primary : root.errorDim
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                            MouseArea {
                                id: acctArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { GmailFeed.selected = acct.modelData.account; list.positionViewAtBeginning(); }
                            }
                        }
                    }
                }
                Row {   // General / Notifications
                    spacing: 6
                    bottomPadding: 8
                    Repeater {
                        model: [ { id: "general", label: "General" }, { id: "notifications", label: "Notifications" } ]
                        delegate: Rectangle {
                            id: catChip
                            required property var modelData
                            readonly property bool picked: GmailFeed.category === modelData.id
                            readonly property int n: GmailFeed.currentInfo ? GmailFeed.catUnread(GmailFeed.currentInfo, modelData.id) : 0
                            implicitWidth: catRow.implicitWidth + 16
                            implicitHeight: 24
                            radius: Theme.radius
                            color: picked ? Qt.alpha(Theme.primary, 0.18) : (catArea.containsMouse ? Theme.hover : "transparent")
                            border.width: 1
                            border.color: picked ? Theme.primary : Qt.alpha(Theme.outline, 0.7)
                            RowLayout {
                                id: catRow
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: catChip.modelData.label
                                    color: Theme.fg
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                }
                                Text {
                                    text: catChip.n > 999 ? "999+" : String(catChip.n)
                                    color: Theme.primary
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                            MouseArea {
                                id: catArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { GmailFeed.category = catChip.modelData.id; list.positionViewAtBeginning(); }
                            }
                        }
                    }
                }
                Item {
                width: list.width
                height: visible ? staleRow.implicitHeight + 8 : 0
                visible: root.error !== ""
                RowLayout {
                    id: staleRow
                    width: parent.width
                    spacing: 6
                    Text {
                        Layout.alignment: Qt.AlignTop
                        text: Icons.alert
                        color: root.errorDim
                        font.family: Theme.iconFont
                        font.pixelSize: 12
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.error
                        color: root.errorDim
                        font.family: Theme.font
                        font.pixelSize: 11
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
            }
            }

            delegate: Rectangle {
                id: row
                required property var modelData
                width: list.width
                implicitHeight: rowCol.implicitHeight + 20
                radius: Theme.radius
                color: rowArea.containsMouse ? Theme.hover : Theme.bgAlt
                border.width: 1
                border.color: Qt.alpha(Theme.outline, 0.7)
                Behavior on color { ColorAnimation { duration: 100 } }

                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: GmailFeed.openMessage(row.modelData)   // read it right here
                }

                ColumnLayout {
                    id: rowCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.from
                            color: Theme.fg
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize
                            font.bold: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        Text {
                            text: root.ago(row.modelData.date, root.nowMs)
                            color: Theme.fgDim
                            font.family: Theme.font
                            font.pixelSize: 11
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.subject
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: row.modelData.snippet ?? ""
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 2
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }

            footer: Item {
                width: list.width
                readonly property int more: root.unread - list.count
                visible: more > 0 && list.count > 0
                height: visible ? 30 : 0
                Text {
                    anchors.centerIn: parent
                    text: `+${parent.more} more unread`
                    color: moreArea.containsMouse ? Theme.primary : Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                    MouseArea {
                        id: moreArea
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.open(root.inboxUrl)
                    }
                }
            }
        }

        // ---- reader: one mail in full, in place of the list
        ColumnLayout {
            id: reader
            anchors.fill: parent
            visible: GmailFeed.reading !== null
            spacing: 8
            readonly property var m: GmailFeed.reading ?? ({})
            readonly property var r: GmailFeed.readResult

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                HeaderButton {
                    glyph: Icons.arrowLeft
                    label: "Inbox"
                    onClicked: GmailFeed.closeMessage()
                }
                Item { Layout.fillWidth: true }
                HeaderButton {
                    glyph: Icons.openInNew
                    label: "Open in Gmail"
                    onClicked: root.open(reader.r?.thread_url || reader.m.thread_url || root.inboxUrl)
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: reader.r?.subject || reader.m.subject || ""
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 2
                    font.bold: true
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: (reader.r?.from || reader.m.from || "")
                              + ((reader.r?.address || reader.m.address) ? `  <${reader.r?.address || reader.m.address}>` : "")
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Text {
                        visible: GmailFeed.multi
                        text: GmailFeed.shortName(reader.m.account)
                        color: Theme.primary
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                    Text {
                        text: root.ago(reader.r?.date || reader.m.date || "", root.nowMs)
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: 11
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.rgba(1, 1, 1, 0.06) }
            Flickable {
                id: readFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentHeight: readText.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: readText
                    width: readFlick.width
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    color: GmailFeed.readError !== "" ? root.errorDim : Theme.fg
                    selectionColor: Qt.alpha(Theme.primary, 0.4)
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    text: GmailFeed.readError !== "" ? GmailFeed.readError
                        : reader.r ? (reader.r.text || "(no text)") + (reader.r.truncated ? "\n\n… (long mail cut here; open it in Gmail for the rest)" : "")
                        : "Loading…"
                }
            }
        }

        // ---- inbox zero
        ColumnLayout {
            anchors.centerIn: parent
            visible: root.loaded && !root.needsSetup && root.messages.length === 0 && GmailFeed.reading === null
            spacing: 6
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Icons.emailCheck
                color: Theme.outline
                font.family: Theme.iconFont
                font.pixelSize: 48
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Inbox zero"
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
                font.bold: true
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "No unread mail"
                color: Theme.fgDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
            }
        }

        // ---- first fetch still running
        Text {
            anchors.centerIn: parent
            visible: !root.loaded && root.error === ""
            text: "Checking mail…"
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
        }

        // ---- failed, nothing to show
        ColumnLayout {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            visible: !root.loaded && root.error !== "" && !root.needsSetup
            spacing: 6
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Icons.emailAlert
                color: Theme.outline
                font.family: Theme.iconFont
                font.pixelSize: 48
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Couldn't load mail"
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
                font.bold: true
            }
            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                horizontalAlignment: Text.AlignHCenter
                text: root.error
                color: root.errorDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
            }
            PillButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                label: root.busy ? "Retrying…" : "Retry"
                onClicked: root.refresh()
            }
        }

        // ---- no credentials: setup instructions
        Flickable {
            id: setup
            anchors.fill: parent
            visible: root.needsSetup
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
                        text: Icons.key
                        color: Theme.primary
                        font.family: Theme.iconFont
                        font.pixelSize: 20
                    }
                    Text {
                        text: "Connect Gmail"
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize + 2
                        font.bold: true
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "Unread mail is read over IMAP (imap.gmail.com, also for Workspace accounts) with a Google app password. Nothing is marked as read."
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    wrapMode: Text.Wrap
                }

                Step {
                    num: "1"
                    text: `Create an app password at <a href="${root.appPasswordUrl}">myaccount.google.com/apppasswords</a> `
                          + `<font color="${Theme.fgDim}">(needs 2-Step Verification)</font>`
                }
                Step {
                    num: "2"
                    text: `Store it in the keyring. At the prompt, enter `
                          + `<font color="${Theme.accent}">address:app-password</font>`
                          + `<font color="${Theme.fgDim}"> (your full mail address, a colon, then the app password; spaces in it are fine)</font>`
                }
                CodeBlock {
                    Layout.leftMargin: 26
                    code: 'secret-tool store --label="qs-gmail" service qs-gmail account gmail'
                }
                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 26
                    text: "More accounts: run it again with another account name (work, gmail2, …); all of them are checked."
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    wrapMode: Text.Wrap
                }

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 26
                    Layout.topMargin: 2
                    text: "or put it in ~/.config/quickshell/gmail.json:"
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                    wrapMode: Text.Wrap
                }
                CodeBlock {
                    Layout.leftMargin: 26
                    code: '{"user": "you@example.com", "app_password": "abcd efgh ijkl mnop"}'
                }
                CodeBlock {
                    Layout.leftMargin: 26
                    code: "chmod 600 ~/.config/quickshell/gmail.json"
                }

                PillButton {
                    Layout.topMargin: 4
                    label: root.busy ? "Checking…" : "Check again"
                    onClicked: root.refresh()
                }
            }
        }
    }
}
