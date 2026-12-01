import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import qs.common

// On-screen display: one small glass pill near the bottom of the focused screen for
// volume / mic mute / brightness / keyboard layout changes. A new event replaces the
// content; it hides after `holdMs` without changes. Clicks pass through (empty mask).
//
//   qs ipc call osd brightness ""        re-read the backlight and show it (brightness keys)
//   qs ipc call osd volume ""            show the current sink volume
//   qs ipc call osd mic ""               show the current source mute state
//   qs ipc call osd layout ""            show the current keyboard layout
// Non-empty values simulate an event (testing):
//   qs ipc call osd volume 35            (or "muted")
//   qs ipc call osd mic muted            (or "on")
//   qs ipc call osd brightness 40
//   qs ipc call osd layout "RU · Russian"
Scope {
    id: root

    readonly property int holdMs: 1500

    // ---- what the pill shows ----
    property string kind: ""          // volume | mic | brightness | layout
    property string icon: ""
    property real level: 0            // 0..1 (bar), < 0 = no bar
    property string valueText: ""     // right-hand text (percentage)
    property string label: ""         // layout: short code ("PL")
    property string sublabel: ""      // layout: long name ("Polish")
    property bool dim: false          // muted: greyed-out bar
    property bool open: false

    // nothing is shown while the shell is starting (sinks binding, files loading, ...)
    property bool armed: false
    Timer { running: true; interval: 1500; onTriggered: root.armed = true }

    function show(k, ic, lvl, val, lab, sub, d) {
        kind = k; icon = ic; level = lvl; valueText = val;
        label = lab || ""; sublabel = sub || ""; dim = !!d;
        open = true;
        hideTimer.restart();
    }
    Timer { id: hideTimer; interval: root.holdMs; onTriggered: root.open = false }

    function pct(v) { return Math.round(Math.max(0, v) * 100) + "%" }

    // ---------------------------------------------------------------- volume / mic
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [root.sink, root.source] }

    function volumeIcon(v, muted) {
        if (muted || v <= 0.005) return Icons.volumeMute;
        return v < 0.34 ? Icons.volumeLow : v < 0.67 ? Icons.volumeMedium : Icons.volume;
    }
    function showVolume(v, muted) {
        show("volume", volumeIcon(v, muted), Math.max(0, Math.min(1, v)), muted ? "mute" : pct(v), "", "", muted);
    }
    function showMic(v, muted) {
        show("mic", muted ? Icons.micOff : Icons.mic, Math.max(0, Math.min(1, v)), muted ? "mute" : pct(v), "", "", muted);
    }

    // Changes only count once the node has been bound for a moment: binding a (new)
    // default sink fills in volume/mute from 0/false, which must not pop the OSD.
    property int sinkArmedId: -1
    property int sourceArmedId: -1
    onSinkChanged: { sinkArmedId = -1; sinkSettle.restart() }
    onSourceChanged: { sourceArmedId = -1; sourceSettle.restart() }
    Timer {
        id: sinkSettle; interval: 600; running: true
        onTriggered: root.sinkArmedId = root.sink && root.sink.ready ? root.sink.id : -1
    }
    Timer {
        id: sourceSettle; interval: 600; running: true
        onTriggered: root.sourceArmedId = root.source && root.source.ready ? root.source.id : -1
    }
    Connections {
        target: root.sink
        function onReadyChanged() { root.sinkArmedId = -1; sinkSettle.restart() }
    }
    Connections {
        target: root.source
        function onReadyChanged() { root.sourceArmedId = -1; sourceSettle.restart() }
    }

    property real lastVol: -1
    property bool lastMuted: false
    function sinkUpdated() {
        const s = sink;
        if (!s || !s.audio) return;
        const v = s.audio.volume, m = s.audio.muted;
        const changed = Math.abs(v - lastVol) > 0.0005 || m !== lastMuted;
        lastVol = v; lastMuted = m;
        if (changed && armed && s.ready && sinkArmedId === s.id) showVolume(v, m);
    }
    Connections {
        target: root.sink ? root.sink.audio : null
        function onVolumeChanged() { root.sinkUpdated() }
        function onMutedChanged() { root.sinkUpdated() }
    }

    property bool lastMicMuted: false
    Connections {
        target: root.source ? root.source.audio : null
        function onMutedChanged() {
            const s = root.source, m = s.audio.muted;
            if (m === root.lastMicMuted) return;
            root.lastMicMuted = m;
            if (root.armed && s.ready && root.sourceArmedId === s.id) root.showMic(s.audio.volume, m);
        }
    }

    // ---------------------------------------------------------------- brightness
    // FileView.watchChanges (inotify) does fire for writes to the sysfs brightness file
    // made from userspace (brightnessctl / logind); it would not see changes made by the
    // firmware itself, so the brightness keys also call `qs ipc call osd brightness ""`.
    // After any trigger the file is re-read every 150ms until it is stable (catches
    // smoothed / delayed writes), then polling stops again.
    property string blDir: ""
    property real blMax: 0
    property real blLast: -1
    property bool blForce: false

    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -r \"$d/brightness\" ] && { echo \"$d\"; break; }; done"]
        stdout: StdioCollector { onStreamFinished: root.blDir = text.trim() }
    }
    FileView {
        id: blMaxFile
        path: root.blDir ? root.blDir + "/max_brightness" : ""
        onLoaded: root.blMax = parseInt(text()) || 0
    }
    FileView {
        id: blFile
        path: root.blDir ? root.blDir + "/brightness" : ""
        watchChanges: true
        onFileChanged: { reload(); blPoll.start() }
        onLoaded: root.brightnessRead(parseInt(text()))
    }
    property int blStable: 0
    Timer {
        id: blPoll
        interval: 150; repeat: true
        onTriggered: {
            if (++root.blStable > 3) { stop(); root.blStable = 0; return }
            blFile.reload();
        }
    }
    function brightnessRead(cur) {
        if (isNaN(cur) || blMax <= 0) { if (!isNaN(cur)) blLast = cur; return }
        const changed = blLast >= 0 && cur !== blLast;
        if (changed) blStable = 0;
        blLast = cur;
        if ((changed || blForce) && armed) {
            blForce = false;
            showBrightness(cur / blMax);
        }
    }
    function brightnessIcon(f) {
        return f < 0.34 ? Icons.brightnessLow : f < 0.67 ? Icons.brightnessMedium : Icons.brightnessHigh;
    }
    function showBrightness(f) {
        show("brightness", brightnessIcon(f), f, pct(f));
    }

    // ---------------------------------------------------------------- keyboard layout
    // Hyprland's `activelayout>>KEYBOARD,LAYOUTNAME` only carries the long name and is sent
    // per keyboard, so the main keyboard's layout codes + active index are looked up with
    // `hyprctl devices -j` (debounced), and the OSD only shows when the layout differs.
    property string lastLayout: ""
    property bool layoutForce: false
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout") layoutDebounce.restart();
        }
    }
    Timer { id: layoutDebounce; interval: 40; onTriggered: { devices.running = false; devices.running = true } }
    Process {
        id: devices
        running: true      // initial state (no OSD)
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let kb = null;
                try {
                    const kbs = JSON.parse(text).keyboards || [];
                    kb = kbs.find(k => k.main) ?? kbs[kbs.length - 1];
                } catch (e) { return }
                if (!kb) return;
                const codes = (kb.layout || "").split(",");
                const code = (codes[kb.active_layout_index] || "").trim().toUpperCase();
                const name = kb.active_keymap || code;
                const key = code + "|" + name;
                const changed = root.lastLayout !== "" && key !== root.lastLayout;
                root.lastLayout = key;
                if ((changed || root.layoutForce) && root.armed) root.showLayout(code, name);
                root.layoutForce = false;
            }
        }
    }
    function showLayout(code, name) {
        show("layout", Icons.keyboard, -1, "", code, name);
    }

    // ---------------------------------------------------------------- IPC
    IpcHandler {
        target: "osd"
        function volume(value: string): void {
            if (value === "") {
                const s = root.sink;
                if (s && s.audio) root.showVolume(s.audio.volume, s.audio.muted);
            } else if (value === "muted" || value === "mute") root.showVolume(root.lastVol, true);
            else root.showVolume((parseFloat(value) || 0) / 100, false);
        }
        function mic(value: string): void {
            const s = root.source;
            const v = s && s.audio ? s.audio.volume : 1;
            if (value === "") { if (s && s.audio) root.showMic(v, s.audio.muted) }
            else root.showMic(v, value === "muted" || value === "mute");
        }
        function brightness(value: string): void {
            if (value === "") { root.blForce = true; blFile.reload(); blPoll.start() }
            else root.showBrightness(Math.max(0, Math.min(100, parseFloat(value) || 0)) / 100);
        }
        function layout(value: string): void {
            if (value === "") { root.layoutForce = true; devices.running = false; devices.running = true; return }
            // "PL · Polish", "PL Polish" or just "Polish"
            const m = value.match(/^\s*(\S+)\s*(?:·|-|\|)?\s*(.*)$/);
            if (m && m[2]) root.showLayout(m[1].toUpperCase(), m[2]);
            else root.showLayout("", value);
        }
        function hide(): void { root.open = false }
    }

    // ---------------------------------------------------------------- window
    PanelWindow {
        id: win
        visible: root.open || pill.opacity > 0
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        // padded around the pill so the drop shadow isn't clipped; the pill's bottom edge
        // sits 80px above the screen bottom
        readonly property int pad: 16
        anchors.bottom: true
        margins.bottom: 80 - pad
        exclusionMode: ExclusionMode.Ignore
        implicitWidth: pill.width + 2 * pad
        implicitHeight: pill.height + 2 * pad
        color: "transparent"
        mask: Region {}
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-osd"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Item {
            id: pill
            x: win.pad; y: win.pad
            height: 40
            width: Math.max(232, row.implicitWidth + 28)
            opacity: root.open ? 1 : 0
            scale: root.open ? 1 : 0.92
            Behavior on opacity { NumberAnimation { duration: root.open ? 120 : 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Glass { anchors.fill: parent; z: -1 }

            Row {
                id: row
                anchors.centerIn: parent
                spacing: 12

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    horizontalAlignment: Text.AlignHCenter
                    text: root.icon
                    font.family: Theme.iconFont
                    font.pixelSize: 18
                    color: root.dim ? Theme.fgDim : Theme.fg
                }

                // bar (volume / mic / brightness)
                Rectangle {
                    visible: root.level >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 132; height: 6
                    radius: Theme.radius
                    color: Qt.rgba(1, 1, 1, 0.12)
                    Rectangle {
                        width: Math.max(height, parent.width * Math.max(0, Math.min(1, root.level)))
                        height: parent.height
                        radius: Theme.radius
                        visible: root.level > 0.001
                        color: root.dim ? Theme.fgDim : Theme.primary
                        Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    visible: root.level >= 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 38
                    horizontalAlignment: Text.AlignRight
                    text: root.valueText
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize
                    font.features: { "tnum": 1 }
                    color: root.dim ? Theme.fgDim : Theme.fg
                }

                // keyboard layout: "PL · Polish"
                Text {
                    visible: root.kind === "layout" && root.label !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.label
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 1
                    font.bold: true
                    color: Theme.accent
                }
                Text {
                    visible: root.kind === "layout" && root.label !== "" && root.sublabel !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: "·"
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 1
                    color: Theme.fgDim
                }
                Text {
                    visible: root.kind === "layout"
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.sublabel
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize + 1
                    color: Theme.fg
                }
            }
        }
    }
}
