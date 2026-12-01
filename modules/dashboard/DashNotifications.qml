import QtQuick
import QtQuick.Layouts
import qs.common
import qs.modules.notifications
import qs.services

// Notification history with do-not-disturb and clear-all.
DashCard {
    id: root
    title: "Notifications"
    glyph: Notifs.dnd ? Icons.bellSleep : Icons.bell

    property real nowMs: Date.now()
    Timer {
        interval: 30000
        repeat: true
        running: Globals.widgetsVisible
        triggeredOnStart: true
        onTriggered: root.nowMs = Date.now()
    }

    component HeaderButton: Rectangle {
        id: hb
        property string glyph
        property string label
        property bool active: false
        property color activeColor: Theme.primary
        signal clicked()
        implicitWidth: hbRow.implicitWidth + 14
        implicitHeight: 24
        radius: Theme.radius
        color: active ? activeColor : (hbArea.containsMouse ? Theme.hover : "transparent")
        border.width: 1
        border.color: active ? activeColor : Theme.outline
        RowLayout {
            id: hbRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                text: hb.glyph
                color: hb.active ? Theme.bg : Theme.fgDim
                font.family: Theme.iconFont
                font.pixelSize: 13
            }
            Text {
                visible: hb.label !== ""
                text: hb.label
                color: hb.active ? Theme.bg : Theme.fgDim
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

    header: [
        Text {
            visible: Notifs.count > 0
            text: Notifs.count
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: 11
            Layout.rightMargin: 4
        },
        HeaderButton {
            glyph: Notifs.dnd ? Icons.bellOff : Icons.bellOutline
            label: root.width >= 440 ? "Do not disturb" : ""
            active: Notifs.dnd
            onClicked: Notifs.dnd = !Notifs.dnd
        },
        HeaderButton {
            visible: Notifs.count > 0
            glyph: Icons.clearAll
            label: root.width >= 340 ? "Clear" : ""
            onClicked: Notifs.clearAll()
        }
    ]

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        spacing: 8
        model: Notifs.history
        boundsBehavior: Flickable.StopAtBounds

        delegate: NotifCard {
            required property var modelData
            width: list.width
            notif: modelData
            nowMs: root.nowMs
            bodyLines: 4
            // jumping to the app's window leaves the widgets workspace by itself; if no
            // window was found but the app handled the action, go back to the last workspace
            onClicked: Notifs.activate(modelData, (focused, hadAction) => {
                if (!focused && hadAction) Globals.dashboardRequest("close");
            })
            onCloseClicked: Notifs.dismiss(modelData)
        }

        // empty state
        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, list.width)
            visible: list.count === 0
            spacing: 6
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Notifs.dnd ? Icons.bellSleep : Icons.bellOutline
                color: Theme.outline
                font.family: Theme.iconFont
                font.pixelSize: 48
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "All caught up"
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 2
                font.bold: true
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.maximumWidth: list.width
                elide: Text.ElideRight
                text: Notifs.dnd ? "Do not disturb is on: only critical popups"
                                 : "New notifications show up here"
                color: Theme.fgDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
            }
        }
    }
}
