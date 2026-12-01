import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import qs.services
import "../dashboard"

// Left-side hub (SUPER+A, `qs ipc call sidepanel ...`): a layer panel docked to the
// left edge that mirrors the widgets workspace — the mini cards and the calendar in a
// narrow left column (DashMini* / DashClock), and one stage area in the centre that
// shows the open mode's full view (DashState.mode, same shared state as the dashboard):
// notifications, mail, agents or the Logseq to-dos. Idle, the stage is empty glass.
// Clicking outside the panel or Escape closes it.
Scope {
    id: root

    IpcHandler {
        target: "sidepanel"
        function toggle(): void { Globals.sidebarOpen = !Globals.sidebarOpen }
        function open(): void { Globals.sidebarOpen = true }
        function close(): void { Globals.sidebarOpen = false }
    }

    PanelWindow {
        id: win
        visible: Globals.sidebarOpen
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-sidepanel"   // blurred by the qs-glass layer rule
        WlrLayershell.keyboardFocus: Globals.sidebarOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // click outside closes
        MouseArea { anchors.fill: parent; onClicked: Globals.sidebarOpen = false }

        Rectangle {
            id: panel
            focus: true
            Keys.onEscapePressed: Globals.sidebarOpen = false

            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
                leftMargin: 8
                topMargin: Theme.barHeight + 6
                bottomMargin: 8
            }
            width: 720
            color: "transparent"

            Glass {
                anchors.fill: parent
                z: -1
                fill: Theme.glassFillStrong   // dense text inside, like the control panel
            }
            // swallow clicks that land on the panel itself
            MouseArea { anchors.fill: parent }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                // ---------------- left column: minis + calendar ----------------
                ColumnLayout {
                    Layout.preferredWidth: 280
                    Layout.fillHeight: true
                    spacing: 10

                    DashMiniNotifications {}
                    DashMiniGmail {}
                    DashMiniAgents {}

                    DashClock {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                    }
                }

                // ---------------- centre stage: the open mode's full view ----------------
                Item {
                    id: stage
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property var views: ({
                        todo: "DashTodo.qml",
                        gmail: "DashGmail.qml",
                        agents: "DashAgents.qml",
                        notifications: "DashNotifications.qml"
                    })

                    Repeater {
                        model: DashState.modes.filter(m => m !== "idle")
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
                                id: loader
                                anchors.fill: parent
                                // kept while fading out, dropped once invisible
                                active: view.current || view.visible
                                source: Qt.resolvedUrl("../dashboard/" + stage.views[view.modelData])
                                // the panel is the glass: the views go without their own
                                onLoaded: { item.bare = true; item.closable = true; }
                            }
                            Connections {
                                target: loader.item
                                ignoreUnknownSignals: true
                                function onCloseClicked() { DashState.close() }
                            }
                        }
                    }

                    // idle: dim hint so the empty glass does not read as broken
                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: DashState.mode === "idle"
                        spacing: 6
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "nothing open"
                            color: Qt.alpha(Theme.fgDim, 0.55)
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize + 1
                            font.bold: true
                            font.letterSpacing: 1.5
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "pick notifications, mail, agents or a calendar day on the left"
                            color: Qt.alpha(Theme.fgDim, 0.35)
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 1
                        }
                    }
                }
            }
        }

        onVisibleChanged: if (visible) panel.forceActiveFocus()
    }
}
