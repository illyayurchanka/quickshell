import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import qs.common

// System tray (click: menu) plus quick volume / brightness sliders.
DashCard {
    id: root
    title: "Tray & controls"
    glyph: Icons.tray

    // ---------------- volume ----------------
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [root.sink] }

    // ---------------- brightness (brightnessctl) ----------------
    property real brightness: -1      // 0..1, < 0 = no backlight
    Process {
        id: brightRead
        command: ["brightnessctl", "-m", "--class=backlight", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(",");
                root.brightness = f.length >= 4 ? parseInt(f[3]) / 100 : -1;
            }
        }
    }
    Process { id: brightSet }
    function setBrightness(v) {
        v = Math.max(0.01, Math.min(1, v));
        brightness = v;
        brightSet.command = ["brightnessctl", "-q", "--class=backlight", "set", Math.round(v * 100) + "%"];
        brightSet.running = true;
    }
    Connections {
        target: Globals
        function onDashboardOpenChanged() { if (Globals.dashboardOpen) brightRead.running = true }
        function onSidebarOpenChanged() { if (Globals.sidebarOpen) brightRead.running = true }
    }
    Component.onCompleted: brightRead.running = true

    component QuickSlider: RowLayout {
        id: qs
        property string glyph
        property real value: 0
        property bool muted: false
        signal moved(real v)
        signal glyphClicked()
        spacing: 10

        Text {
            text: qs.glyph
            color: qs.muted ? Theme.fgDim : Theme.primary
            font.family: Theme.iconFont
            font.pixelSize: 18
            Layout.preferredWidth: 20
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: qs.glyphClicked()
            }
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: 20
            Rectangle {
                id: trk
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                height: 6
                radius: Theme.radius
                color: Theme.outline
                Rectangle {
                    width: Math.max(height, parent.width * Math.max(0, Math.min(1, qs.value)))
                    height: parent.height
                    radius: Theme.radius
                    color: qs.muted ? Theme.fgDim : Theme.primary
                }
            }
            Rectangle {
                x: Math.max(0, Math.min(parent.width - width, parent.width * qs.value - width / 2))
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                radius: Theme.radius
                color: Theme.fg
                visible: sliderArea.containsMouse || sliderArea.pressed
            }
            MouseArea {
                id: sliderArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function upd(m) { qs.moved(Math.max(0, Math.min(1, m.x / width))) }
                onPressed: m => upd(m)
                onPositionChanged: m => { if (pressed) upd(m) }
                onWheel: w => qs.moved(Math.max(0, Math.min(1, qs.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
            }
        }
        Text {
            text: Math.round(qs.value * 100) + "%"
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: 11
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
        }
    }

    // side by side when wide, sliders under the icons when narrow
    GridLayout {
        id: lay
        anchors.fill: parent
        readonly property bool wide: width >= 480
        clip: !wide     // stacked in a short card: cut, don't spill out of it
        columns: wide ? 2 : 1
        columnSpacing: 24
        rowSpacing: 8

        // tray icons
        Flow {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 6
            visible: SystemTray.items.values.length > 0

            Repeater {
                model: SystemTray.items
                delegate: TrayButton {
                    // tooltip above when the card's bottom edge is close
                    tipAbove: hovered && mapToItem(root, 0, height).y + 40 > root.height
                }
            }
        }
        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            visible: SystemTray.items.values.length === 0
            text: "No tray items"
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
        }

        ColumnLayout {
        Layout.fillWidth: !lay.wide
        Layout.preferredWidth: lay.wide ? Math.min(300, lay.width / 2) : -1
        Layout.alignment: Qt.AlignVCenter
        spacing: 8
        QuickSlider {
            Layout.fillWidth: true
            visible: root.sink?.audio != null
            glyph: root.sink?.audio?.muted ? Icons.volumeMute : Icons.volume
            muted: root.sink?.audio?.muted ?? false
            value: root.sink?.audio?.volume ?? 0
            onMoved: v => { if (root.sink?.audio) root.sink.audio.volume = v }
            onGlyphClicked: if (root.sink?.audio) root.sink.audio.muted = !root.sink.audio.muted
        }
        QuickSlider {
            Layout.fillWidth: true
            visible: root.brightness >= 0
            glyph: Icons.brightness
            value: root.brightness
            onMoved: v => root.setBrightness(v)
        }
        }
    }
}
