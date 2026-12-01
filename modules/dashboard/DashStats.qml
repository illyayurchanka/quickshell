import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.common

// CPU / RAM / disk / battery gauges, CPU history and uptime. Polls only while the dashboard is open.
DashCard {
    id: root
    title: "System"
    glyph: Icons.chip

    property real cpu: 0          // 0..1
    property var cpuHist: []
    property var lastCpu: null    // [idle, total]
    property real memTotal: 0     // kB
    property real memUsed: 0
    property real diskTotal: 0    // bytes
    property real diskUsed: 0
    property real uptime: 0       // s
    property int ticks: 0

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBat: bat?.isLaptopBattery ?? false
    readonly property real batPct: (bat?.percentage ?? 0) * (bat?.percentage > 1 ? 1 : 100)

    function gib(kb) { return (kb / 1048576).toFixed(1) }
    function gb(b) { return Math.round(b / 1e9) }
    function dur(s) {
        s = Math.floor(s);
        const d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60);
        return d > 0 ? `${d}d ${h}h ${m}m` : h > 0 ? `${h}h ${m}m` : `${m}m`;
    }
    readonly property string batState: {
        if (!hasBat) return "";
        switch (bat.state) {
        case UPowerDeviceState.Charging:
            return "Charging" + (bat.timeToFull > 0 ? ` · full in ${dur(bat.timeToFull)}` : "");
        case UPowerDeviceState.Discharging:
            return "On battery" + (bat.timeToEmpty > 0 ? ` · ${dur(bat.timeToEmpty)} left` : "");
        case UPowerDeviceState.FullyCharged: return "Fully charged";
        case UPowerDeviceState.PendingCharge: return "Plugged in, not charging";
        }
        return UPower.onBattery ? "On battery" : "Plugged in";
    }

    Timer {
        interval: 2000
        repeat: true
        running: Globals.widgetsVisible
        triggeredOnStart: true
        onTriggered: {
            statFile.reload();
            memFile.reload();
            upFile.reload();
            if (root.ticks++ % 15 === 0) df.running = true;
        }
    }

    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: {
            const f = text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
            const idle = f[3] + (f[4] || 0);
            const total = f.reduce((a, b) => a + b, 0);
            if (root.lastCpu) {
                const dt = total - root.lastCpu[1];
                root.cpu = dt > 0 ? Math.max(0, Math.min(1, 1 - (idle - root.lastCpu[0]) / dt)) : 0;
                root.cpuHist = [...root.cpuHist, root.cpu].slice(-60);
            }
            root.lastCpu = [idle, total];
        }
    }
    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: {
            const t = text();
            const get = k => Number((t.match(new RegExp("^" + k + ":\\s+(\\d+)", "m")) ?? [0, 0])[1]);
            root.memTotal = get("MemTotal");
            root.memUsed = root.memTotal - get("MemAvailable");
        }
    }
    FileView {
        id: upFile
        path: "/proc/uptime"
        onLoaded: root.uptime = Number(text().split(" ")[0])
    }
    Process {
        id: df
        command: ["df", "-B1", "--output=size,used", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split("\n").pop().trim().split(/\s+/).map(Number);
                root.diskTotal = f[0];
                root.diskUsed = f[1];
            }
        }
    }

    component Key: Text {
        color: Theme.fgDim
        font.family: Theme.font
        font.pixelSize: 11
    }
    component Val: Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        color: Theme.fg
        font.family: Theme.font
        font.pixelSize: 11
        elide: Text.ElideLeft
    }

    component Gauge: Item {
        id: g
        property real value: 0        // 0..1
        property string label
        property string glyph
        property color tint: value > 0.85 ? Theme.error : value > 0.65 ? Theme.warn : Theme.primary
        implicitWidth: 72
        implicitHeight: 72 + 18

        Shape {
            width: 72
            height: 72
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Theme.outline
                strokeWidth: 5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 36; centerY: 36; radiusX: 32; radiusY: 32; startAngle: 135; sweepAngle: 270 }
            }
            ShapePath {
                strokeColor: g.tint
                strokeWidth: 5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 36; centerY: 36; radiusX: 32; radiusY: 32; startAngle: 135
                    sweepAngle: 270 * Math.max(0.001, Math.min(1, g.value))
                    Behavior on sweepAngle { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
        }
        Column {
            x: 36 - width / 2
            y: 36 - height / 2 + 2
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: g.glyph
                color: g.tint
                font.family: Theme.iconFont
                font.pixelSize: 14
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Math.round(g.value * 100) + "%"
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                font.bold: true
            }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            text: g.label
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: 11
        }
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        spacing: 10
        clip: true
        // the CPU history only when gauges + details leave room for it
        readonly property bool showChart: height - gauges.implicitHeight - details.implicitHeight - 3 * spacing >= 50

        // gauges wrap onto more rows when the card is narrow
        GridLayout {
            id: gauges
            Layout.fillWidth: true
            columns: Math.max(1, Math.min(root.hasBat ? 4 : 3, Math.floor(col.width / 76)))
            columnSpacing: 0
            rowSpacing: 6
            Gauge { Layout.fillWidth: true; value: root.cpu; label: "CPU"; glyph: Icons.chip }
            Gauge { Layout.fillWidth: true; value: root.memTotal ? root.memUsed / root.memTotal : 0; label: "RAM"; glyph: Icons.memory }
            Gauge { Layout.fillWidth: true; value: root.diskTotal ? root.diskUsed / root.diskTotal : 0; label: "Disk"; glyph: Icons.disk }
            Gauge {
                Layout.fillWidth: true
                visible: root.hasBat
                value: root.batPct / 100
                label: "Battery"
                glyph: Icons.battery(root.batPct, !UPower.onBattery)
                tint: root.batPct < 15 ? Theme.error : root.batPct < 40 ? Theme.warn : Theme.accent
            }
        }

        // CPU history (last 2 minutes)
        RowLayout {
            visible: col.showChart
            Layout.fillWidth: true
            Layout.topMargin: 4
            Key { text: "CPU · last 2 min"; Layout.fillWidth: true }
            Key { text: "peak " + Math.round(Math.max(0, ...root.cpuHist) * 100) + "%" }
        }
        Item {
            id: chart
            visible: col.showChart
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 30
            readonly property int samples: 60
            readonly property real barW: (width - (samples - 1) * 2) / samples

            Repeater {   // guide lines at 50% / 100%
                model: [0, 0.5, 1]
                delegate: Rectangle {
                    required property real modelData
                    x: 0
                    y: Math.round((chart.height - 1) * (1 - modelData))
                    width: chart.width
                    height: 1
                    color: Qt.alpha(Theme.outline, modelData === 0 ? 1 : 0.5)
                }
            }
            Repeater {
                model: root.cpuHist
                delegate: Rectangle {
                    required property real modelData
                    required property int index
                    x: chart.width - (root.cpuHist.length - index) * (chart.barW + 2) + 2
                    y: chart.height - height
                    width: chart.barW
                    height: Math.max(2, chart.height * modelData)
                    radius: Theme.radius
                    color: modelData > 0.85 ? Theme.error : modelData > 0.65 ? Theme.warn : Theme.primary
                    opacity: 0.8
                }
            }
        }

        Item { visible: !col.showChart; Layout.fillHeight: true }

        GridLayout {
            id: details
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 12
            rowSpacing: 3
            Key { text: "Memory" }
            Val { text: `${root.gib(root.memUsed)} / ${root.gib(root.memTotal)} GiB` }
            Key { text: "Disk /" }
            Val { text: `${root.gb(root.diskUsed)} / ${root.gb(root.diskTotal)} GB` }
            Key { text: "Battery"; visible: root.hasBat }
            Val { text: `${Math.round(root.batPct)}% · ${root.batState}`; visible: root.hasBat }
            Key { text: "Uptime" }
            Val { text: root.dur(root.uptime) }
        }
    }
}
