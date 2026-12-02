import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common
import "../../assets/ascii-cat.js" as AsciiCat
import "../settings/parts/geo3d.js" as Geo
import qs.modules.settings.parts
import qs.services

// Left-side hub (SUPER+A, the bar's clock, `qs ipc call sidepanel ...`): one tall narrow panel hugging
// the left edge of the screen — the three counters (notifications /
// unread / working) on top, the month calendar (DashClock, clockless) at the bottom, and
// the middle space is the stage: clicking a counter (or a calendar day) shows that
// mode's full view there (DashState.mode). Clicking outside
// or Escape closes it.
Scope {
    id: root

    // true from close() until the pill-style close has finished (shrink 460 ms +
    // fade 260 ms), so the window stays mapped while the panel shrinks and fades
    // away instead of vanishing instantly
    property bool closing: false

    function close() {
        closing = true
        Globals.sidebarOpen = false
        closeDelay.restart()
    }

    IpcHandler {
        target: "sidepanel"
        function toggle(): void { Globals.sidebarOpen ? root.close() : open() }
        function open(): void { Globals.sidebarOpen = true }
        function close(): void { root.close() }
    }

    // closed from elsewhere (e.g. the bar's clock): still play the pill-style close
    Connections {
        target: Globals
        function onSidebarOpenChanged() {
            if (!Globals.sidebarOpen && !root.closing) { root.closing = true; closeDelay.restart(); }
        }
    }

    Timer {
        id: closeDelay
        interval: 800   // a beat longer than shrink (460) + fade (260)
        onTriggered: root.closing = false
    }

    // one counter of the hub row: big number with the ghost glyph tucked behind it,
    // caption below; clicking opens / closes that mode in the stage (DashState)
    component Count: Item {
        id: ct
        property string mode
        property string glyph
        property string number: "0"
        property string caption: ""
        property bool pulse: false
        readonly property bool active: DashState.mode === mode

        implicitWidth: 110
        implicitHeight: body.implicitHeight

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: DashState.toggle(ct.mode)
        }

        ColumnLayout {
            id: body
            anchors { left: parent.left; right: parent.right }
            spacing: 0

            Item {
                Layout.alignment: Qt.AlignLeft
                Layout.fillWidth: true
                implicitWidth: numText.implicitWidth + 37
                implicitHeight: numText.implicitHeight

                Text {   // ghost glyph: painted first, so the number covers it
                    id: ghost
                    anchors {
                        left: numText.right; leftMargin: -7
                        verticalCenter: numText.verticalCenter; verticalCenterOffset: 6
                    }
                    text: ct.glyph
                    color: Qt.alpha(Theme.fgDim, 0.15)
                    font.family: Theme.iconFont
                    font.pixelSize: 44
                }
                Text {
                    id: numText
                    text: ct.number
                    color: ct.active ? Theme.fg : Qt.alpha(Theme.fgDim, 0.72)
                    font.family: Theme.font
                    font.pixelSize: 56
                    font.bold: true
                    font.letterSpacing: -1
                }
                Rectangle {   // live dot while something is working
                    visible: ct.pulse
                    anchors { right: numText.left; rightMargin: 4; top: numText.top; topMargin: 6 }
                    width: 7; height: 7; radius: Theme.radius
                    color: Theme.accent
                    SequentialAnimation on opacity {
                        running: ct.pulse && Globals.sidebarOpen
                        loops: Animation.Infinite
                        alwaysRunToEnd: true
                        NumberAnimation { to: 0.3; duration: 900; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                    }
                }
            }
            Text {
                Layout.alignment: Qt.AlignLeft
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: ct.caption
                color: Qt.alpha(Theme.fgDim, 0.9)
                font.family: Theme.font
                font.pixelSize: 13
                font.letterSpacing: 1
            }
        }
    }

    PanelWindow {
        id: win
        // stays up while the panel fades out, then hides
        visible: Globals.sidebarOpen || root.closing
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-sidepanel"   // blurred by the qs-glass layer rule
        WlrLayershell.keyboardFocus: Globals.sidebarOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // click outside the panel closes
        MouseArea { anchors.fill: parent; onClicked: root.close() }

        Rectangle {
            id: panel
            // closes like the bar pill: shrink 360 -> 26 (460 ms) while fully opaque,
            // THEN fade out (260 ms); opens with the pill's 140 ms fade-in while the
            // width unfolds; `closing` keeps the window mapped through all of it
            x: 8
            readonly property bool shrinking: width > 26.5
            opacity: Globals.sidebarOpen || shrinking ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Globals.sidebarOpen ? 140 : 260; easing.type: Easing.OutCubic } }
            width: Globals.sidebarOpen ? 360 : 26
            Behavior on width { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
            clip: true
            anchors { top: parent.top; bottom: parent.bottom; topMargin: 54; bottomMargin: 28 }
            radius: 6
            color: "transparent"
            focus: true
            Keys.onEscapePressed: root.close()

            MouseArea { anchors.fill: parent }   // swallow clicks that land on the panel

            Glass {
                anchors.fill: parent
                z: -1
                fill: Theme.panelFill
                radius: 6
            }

            // faint wireframe globe behind everything, as in the control panel. No coin here
            // to drive it, so it idles at the control panel's globe speed (0.6 deg/tick * 0.3);
            // scrolling over the panel gives it a push that eases back to the idle spin.
            Item {
                id: globeBody
                anchors.fill: parent
                signal globeScrolled(real steps)
                property var globeRot: Geo.rotX(-12)   // tilted a little, so the parallels read as rings
                readonly property point coinCenter: Qt.point(-1, -1)   // -1: centre on the panel
                readonly property real idleSpeed: 0.18
                property real vel: idleSpeed
                onGlobeScrolled: steps => vel += steps * 1.5

                FrameAnimation {
                    property real acc: 0
                    running: Globals.sidebarOpen
                    onTriggered: {
                        acc += frameTime;
                        if (acc < 1 / 62) return;
                        const k = Math.min(4, acc * 60);
                        acc = 0;
                        globeBody.vel += (globeBody.idleSpeed - globeBody.vel) * 0.025 * k;
                        globeBody.globeRot = Geo.turn(globeBody.globeRot, 0, globeBody.vel * k);
                    }
                }
                GlobeBackdrop {
                    body: globeBody
                    anchors { fill: parent; margins: 1 }
                    radius: 6
                }
            }

            ColumnLayout {
                id: stageCol
                anchors.fill: parent
                anchors { leftMargin: 24; rightMargin: 24; topMargin: 24; bottomMargin: 24 }
                spacing: 0

                Row {   // three counters on a 110 px pitch
                    spacing: 0

                    Count {
                        mode: "notifications"
                        glyph: Notifs.dnd ? Icons.bellSleep : Icons.bell
                        number: String(Notifs.count)
                        caption: Notifs.dnd ? "do not disturb"
                              : Notifs.count === 1 ? "notification" : "notifications"
                    }
                    Count {
                        mode: "gmail"
                        glyph: Icons.gmail
                        number: GmailFeed.loaded ? (GmailFeed.generalUnread > 999 ? "999+" : String(GmailFeed.generalUnread)) : "–"
                        caption: GmailFeed.multi ? `unread · ${GmailFeed.accounts.length}` : "unread"
                    }
                    Count {
                        mode: "agents"
                        glyph: Icons.robot
                        number: String(AgentsFeed.busyCount)
                        pulse: AgentsFeed.busyCount > 0
                        caption: AgentsFeed.agents.length > AgentsFeed.busyCount
                               ? `working · ${AgentsFeed.agents.length - AgentsFeed.busyCount} other` : "working"
                    }
                }

                // stage: the middle space shows the active mode's full view
                Item {
                    id: stage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.topMargin: 12

                    readonly property var views: ({
                        todo: "DashTodo.qml",
                        gmail: "DashGmail.qml",
                        agents: "DashAgents.qml",
                        notifications: "DashNotifications.qml"
                    })

                    // nothing selected: the dancing ASCII cat (assets/ascii-cat.js), text on the glass
                    Item {
                        id: cat
                        anchors.fill: parent
                        readonly property bool current: DashState.mode === "idle"
                        property int frame: 0
                        opacity: current ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                        Timer {
                            interval: AsciiCat.delay
                            repeat: true
                            running: cat.visible && Globals.sidebarOpen
                            onTriggered: cat.frame = (cat.frame + 1) % AsciiCat.frames.length
                        }
                        Text {
                            id: catText
                            anchors.centerIn: parent
                            // scale the fixed-size art to fit the stage
                            scale: Math.min(cat.width * 0.9 / implicitWidth, cat.height * 0.9 / implicitHeight)
                            text: AsciiCat.frames[cat.frame]
                            color: Theme.fgDim
                            opacity: 0.85
                            font.family: Theme.font
                            font.pixelSize: 12
                            lineHeight: 1.0
                            textFormat: Text.PlainText
                        }
                    }

                    Repeater {
                        model: DashState.modes.filter(m => m !== "idle")
                        delegate: Item {
                            id: view
                            required property string modelData

                            // true while this view's mode is the active one
                            readonly property bool current: DashState.mode === modelData

                            // spans the panel end to end, centred (the view's own 16 px padding
                            // is the inset), regardless of the column's margins
                            x: -(stage.x + stageCol.anchors.leftMargin)
                            width: panel.width
                            anchors { top: parent.top; bottom: parent.bottom }
                            opacity: view.current ? 1 : 0
                            visible: opacity > 0
                            enabled: view.current
                            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            Loader {
                                id: loader
                                anchors.fill: parent
                                active: view.current || view.visible
                                source: Qt.resolvedUrl(stage.views[view.modelData])
                                onLoaded: item.bare = true   // no close cross: the counter above toggles it
                            }
                            Connections {
                                target: loader.item
                                ignoreUnknownSignals: true
                                function onCloseClicked() { DashState.close() }
                            }
                        }
                    }
                }

                DashClock {
                    Layout.fillWidth: true
                    clockless: true
                    bare: true
                    padding: 0
                }
            }
        }

        onVisibleChanged: if (visible) panel.forceActiveFocus()
    }
}
