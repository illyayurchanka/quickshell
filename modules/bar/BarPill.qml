import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import qs.common

// The bar's glass pill (used by Bar.qml; also loaded standalone by the dev test window).
// Resting state is just the Framework gear. Clicking the gear spins it and slides the pill
// open to the right:
//   [ gear | date + time | cpu | ram | battery % (below 40%) | control panel ]
// Unfolds to a fixed width; equal flexible gaps spread cpu / ram / battery / volume evenly.
// A second gear click collapses it; it also collapses by itself after ~6s without hover,
// but stays open while the sidebar is open.
// Battery below 40% is always flagged by a tinted dot on the gear.
// Hidden (faded out) unless it is open, the pointer is near the top-left corner (`near`, from
// Bar.qml's hover zone) or on the pill, or the battery is critical (below 15%).
// Its width animates; Bar.qml's input mask follows this item, so it tracks the animation.
Item {
    id: bar
    readonly property int pillHeight: 26
    readonly property int inset: 2          // segment highlight inset inside the pill
    readonly property int gearSize: 18

    // ---- expand / collapse ----
    property bool open: false               // user-expanded (gear click)
    readonly property bool pinned: Globals.sidebarOpen
    readonly property bool expanded: open || pinned
    property bool near: false               // pointer in Bar.qml's corner hover zone
    // stays visible while the width is still animating closed, so it slides back to the
    // gear first and only then fades out
    readonly property bool collapsing: width > collapsedWidth + 0.5

    // cpu / ram usage, read from /proc only while the pill is open
    property real cpu: 0            // 0..1
    property var lastCpu: null      // [idle, total]
    property real memPct: 0         // 0..1
    readonly property bool cpuHot: cpu > 0.85
    readonly property bool ramHot: memPct > 0.85
    readonly property bool shown: expanded || collapsing || near || pillHover.hovered || (hasBattery && batPct < 15)
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: shown ? 140 : 260; easing.type: Easing.OutCubic } }
    // after the panel / widgets close, linger open and auto-collapse like a click-open
    onPinnedChanged: if (pinned) open = true

    // gear spins forward when opening, back when closing
    property real gearAngle: 0
    onExpandedChanged: gearAngle += expanded ? 180 : -180

    Timer {
        id: autoCollapse
        interval: 700           // collapse shortly after the pointer leaves
        running: bar.open && !bar.pinned && !pillHover.hovered && !gestureHold.running
        onTriggered: bar.open = false
    }

    // opened from outside (touchpad swipe → `qs ipc call bar open`): the pointer isn't on
    // the pill, so hold it open for a while before the normal hover auto-collapse applies
    Timer { id: gestureHold; interval: 4000 }
    Connections {
        target: Globals
        // collapse in step with the side panel's slide-out (same 460 ms OutCubic),
        // instead of lingering until the auto-collapse timer fires
        function onSidebarOpenChanged() {
            if (!Globals.sidebarOpen) bar.open = false
        }
        function onBarRequest(action) {
            const want = action === "toggle" ? !bar.expanded : action === "open"
            if (want) { bar.open = true; gestureHold.restart() }
            else { gestureHold.stop(); bar.open = false }
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: bar.expanded
        triggeredOnStart: true
        onTriggered: { statFile.reload(); memFile.reload() }
    }
    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: {
            const f = text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
            const idle = f[3] + (f[4] || 0);
            const total = f.reduce((a, b) => a + b, 0);
            if (bar.lastCpu) {
                const dt = total - bar.lastCpu[1];
                bar.cpu = dt > 0 ? Math.max(0, Math.min(1, 1 - (idle - bar.lastCpu[0]) / dt)) : 0;
            }
            bar.lastCpu = [idle, total];
        }
    }
    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: {
            const get = k => Number((text().match(new RegExp("^" + k + ":\\s+(\\d+)", "m")) ?? [0, 0])[1]);
            const total = get("MemTotal");
            bar.memPct = total ? (total - get("MemAvailable")) / total : 0;
        }
    }

    // battery state
    readonly property var dev: UPower.displayDevice
    property real batPctOverride: -1       // dev test window only
    readonly property real batPct: batPctOverride >= 0 ? batPctOverride
        : (dev?.percentage ?? 0) * (dev?.percentage > 1 ? 1 : 100)
    readonly property bool hasBattery: batPctOverride >= 0 || (dev?.isLaptopBattery ?? false)
    readonly property bool batLow: hasBattery && batPct < 40   // gear dot + tinted rim
    readonly property bool batShown: hasBattery                 // % always shown in the pill
    readonly property color batTint: batPct < 15 ? Theme.error : Theme.warn

    // audio readout for the expanded pill
    readonly property bool sinkMuted: Pipewire.defaultAudioSink?.audio?.muted ?? false
    readonly property real volPct: {
        const a = Pipewire.defaultAudioSink?.audio;
        return a && !a.muted ? Math.round(a.volume * 100) : 0;
    }

    // one clickable part of the pill, with its own hover / active highlight
    component Segment: Rectangle {
        id: seg
        property bool active: false
        property bool interactive: true
        property bool tappable: interactive
        property int pad: 8
        property int gap: 8                     // icon ↔ value
        default property alias content: segRow.data
        signal clicked()

        implicitWidth: segRow.implicitWidth + 2 * pad
        implicitHeight: bar.pillHeight - 2 * bar.inset
        radius: Theme.radius
        color: "transparent"   // no hover/active highlight (user preference)
        Behavior on color { ColorAnimation { duration: 120 } }

        HoverHandler {
            id: segHover
            enabled: seg.interactive
            cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
            enabled: seg.tappable
            onTapped: seg.clicked()
        }
        RowLayout {
            id: segRow
            anchors.centerIn: parent
            spacing: seg.gap
        }
    }
    component Divider: Rectangle {
        implicitWidth: 1
        implicitHeight: bar.pillHeight - 12
        color: Theme.glassEdge
    }

    height: bar.pillHeight
    readonly property real collapsedWidth: gearSeg.implicitWidth + 2 * bar.inset
    readonly property int expandedWidth: 360   // same width as the sidebar (SidePanel.qml)
    width: bar.expanded ? expandedWidth : collapsedWidth
    Behavior on width { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }

    // expands on hover (no click needed)
    HoverHandler { id: pillHover; onHoveredChanged: if (hovered) bar.open = true }

    Glass {
        anchors.fill: parent
        fill: Theme.glassFill
        edge: bar.batLow ? Qt.alpha(bar.batTint, 0.5) : Theme.glassEdge
        shadowBlur: 10
    }

    Item {
        anchors.fill: parent
        clip: true

        RowLayout {
            id: segments
            x: bar.inset
            width: parent.width - 2 * bar.inset
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            // ---- Framework gear: expand / collapse ----
            Segment {
                id: gearSeg
                pad: 2
                onClicked: bar.open = !bar.expanded

                Item {
                    implicitWidth: bar.gearSize
                    implicitHeight: bar.gearSize

                    Image {
                        anchors.fill: parent
                        source: Quickshell.shellPath("assets/framework.svg")
                        sourceSize: Qt.size(bar.gearSize * 2, bar.gearSize * 2)
                        smooth: true
                        antialiasing: true
                        rotation: bar.gearAngle
                        Behavior on rotation {
                            NumberAnimation { duration: 560; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
                        }
                    }
                    // low battery: always visible, also while collapsed
                    Rectangle {
                        visible: bar.batLow
                        anchors { right: parent.right; top: parent.top; margins: -2 }
                        width: 7
                        height: 7
                        radius: Theme.radius
                        color: bar.batTint
                        border.width: 1
                        border.color: Theme.bg
                    }
                }
            }

            // ---- revealed when expanded ----
            RowLayout {
                spacing: 6
                opacity: bar.expanded ? 1 : 0
                enabled: bar.expanded
                Behavior on opacity { NumberAnimation { duration: bar.expanded ? 320 : 160 } }

                Divider {}

                // clock: toggles the sidebar (SidePanel.qml)
                Segment {
                    active: Globals.sidebarOpen
                    onClicked: Globals.sidebarOpen = !Globals.sidebarOpen

                    SystemClock { id: clock; precision: SystemClock.Minutes }
                    Text {
                        text: Qt.formatDateTime(clock.date, "ddd d MMM")
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                    }
                    Text {
                        text: Qt.formatDateTime(clock.date, "HH:mm")
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }   // equal gaps between the stats
                // cpu / ram usage
                Segment {
                    interactive: false
                    pad: 0
                    gap: 4
                    Text {
                        text: Icons.chip
                        color: bar.cpuHot ? bar.batTint : Theme.fgDim
                        font.family: Theme.iconFont
                        font.pixelSize: Theme.fontSize
                    }
                    Text {
                        text: Math.round(bar.cpu * 100) + "%"
                        color: bar.cpuHot ? bar.batTint : Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        font.bold: true
                    }
                }
                Item { Layout.fillWidth: true }   // equal gaps between the stats
                Segment {
                    interactive: false
                    pad: 0
                    gap: 4
                    Text {
                        text: Icons.memory
                        color: bar.ramHot ? bar.batTint : Theme.fgDim
                        font.family: Theme.iconFont
                        font.pixelSize: Theme.fontSize
                    }
                    Text {
                        text: Math.round(bar.memPct * 100) + "%"
                        color: bar.ramHot ? bar.batTint : Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true; visible: bar.batShown }
                // battery percentage
                Segment {
                    visible: bar.batShown
                    interactive: false
                    pad: 0
                    gap: 4
                    Text {
                        text: Icons.battery(bar.batPct, !UPower.onBattery)
                        color: bar.batLow ? bar.batTint : Theme.fg
                        font.family: Theme.iconFont
                        font.pixelSize: Theme.fontSize + 2
                    }
                    Text {
                        text: Math.round(bar.batPct) + "%"
                        color: bar.batLow ? bar.batTint : Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }   // equal gaps between the stats
                // volume: percentage of the default sink, muted shows the muted icon
                Segment {
                    interactive: false
                    pad: 0
                    gap: 4
                    Text {
                        text: bar.sinkMuted ? Icons.volumeMute : Icons.volume
                        color: Theme.fgDim
                        font.family: Theme.iconFont
                        font.pixelSize: Theme.fontSize
                    }
                    Text {
                        text: Math.round(bar.volPct) + "%"
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        font.bold: true
                    }
                }

                Item { Layout.fillWidth: true }   // equal gaps between the stats
                // control panel
                Segment {
                    pad: 4
                    active: Globals.settingsOpen
                    onClicked: Globals.settingsOpen = !Globals.settingsOpen
                    Text {
                        text: String.fromCodePoint(0xF062E)   // mdi tune
                        color: Globals.settingsOpen ? Theme.fg : Theme.primary
                        font.family: Theme.iconFont
                        font.pixelSize: Theme.fontSize + 3
                    }
                }
            }
        }
    }
}
