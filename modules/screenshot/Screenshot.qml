import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common

// Region selector for ~/.local/bin/qs-screenshot.
//   qs ipc call screenshot select              overlay over the live screen
//   qs ipc call screenshot selectFrozen <png>  overlay showing a grab of the screen (freeze frame)
//   qs ipc call screenshot cancel
// Drag to select (release confirms), click a window to take all of it, Enter confirms the
// current selection / hovered window, Esc or right-click cancels (so does a config reload). Once the overlay is hidden,
// "x,y wxh" (global logical px, "" = cancelled) is written to $XDG_RUNTIME_DIR/qs-screenshot.result.
Scope {
    id: root

    readonly property string resultPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-screenshot.result"

    property bool active: false
    property var target: null          // ShellScreen the overlay is on (fixed while open)
    property string frozen: ""         // freeze-frame png ("" = live screen)
    property var windows: []           // [{x, y, w, h}] overlay-local, topmost first
    property string pending: ""        // result written after the overlay is gone

    IpcHandler {
        target: "screenshot"
        function select(): void { root.start("") }
        function selectFrozen(path: string): void { root.start(path) }
        function cancel(): void { if (root.active) root.finish("") }
    }

    function start(freeze) {
        writer.running = false;
        report.stop();
        target = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        windows = [];
        frozen = freeze;
        sel.reset();
        clients.running = false;
        clients.running = true;
        active = true;
    }

    // hide first, report a few frames later so the overlay can't end up in a grab
    function finish(geom) {
        pending = geom;
        active = false;
        frozen = "";
        report.restart();
    }

    function confirm(r) {
        if (!r || r.w < 1 || r.h < 1) return;
        finish(`${Math.round(r.x + target.x)},${Math.round(r.y + target.y)} ${Math.round(r.w)}x${Math.round(r.h)}`);
    }

    // a config reload while selecting destroys this scope: tell the waiting script "cancelled"
    Component.onDestruction: if (active || report.running)
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" > "$2.tmp" && mv -f "$2.tmp" "$2"',
                                 "sh", active ? "" : pending, resultPath])

    Timer {
        id: report
        interval: 80
        onTriggered: {
            writer.command = ["sh", "-c", 'printf "%s" "$1" > "$2.tmp" && mv -f "$2.tmp" "$2"',
                              "sh", root.pending, root.resultPath];
            writer.running = true;
        }
    }
    Process { id: writer }

    // visible client rects (active + special workspaces of all monitors), clipped to the screen
    Process {
        id: clients
        command: ["sh", "-c", "hyprctl -j monitors; echo; echo @@; hyprctl -j clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("\n@@\n");
                if (parts.length !== 2 || !root.target) return;
                let mons, cls;
                try { mons = JSON.parse(parts[0]); cls = JSON.parse(parts[1]); } catch (e) { return; }
                const special = new Set(mons.filter(m => m.specialWorkspace?.name).map(m => m.specialWorkspace.id));
                const shown = new Set(mons.map(m => m.activeWorkspace?.id));
                const rank = c => special.has(c.workspace.id) ? 0 : c.fullscreen ? 1 : c.floating ? 2 : 3;
                const s = root.target;
                root.windows = cls
                    .filter(c => c.mapped && !c.hidden && (shown.has(c.workspace.id) || special.has(c.workspace.id)))
                    .sort((a, b) => rank(a) - rank(b) || a.focusHistoryID - b.focusHistoryID)
                    .map(c => {
                        const x1 = Math.max(c.at[0], s.x), y1 = Math.max(c.at[1], s.y);
                        const x2 = Math.min(c.at[0] + c.size[0], s.x + s.width);
                        const y2 = Math.min(c.at[1] + c.size[1], s.y + s.height);
                        return { x: x1 - s.x, y: y1 - s.y, w: x2 - x1, h: y2 - y1 };
                    })
                    .filter(r => r.w > 0 && r.h > 0);
            }
        }
    }

    PanelWindow {
        id: win
        screen: root.target
        visible: root.active && root.target !== null
                 && (root.frozen === "" || shot.status === Image.Ready || shot.status === Image.Error)

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-screenshot"
        WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: if (visible) keys.forceActiveFocus()

        Image {
            id: shot
            anchors.fill: parent
            source: root.frozen ? "file://" + root.frozen : ""
            cache: false
            smooth: true
            mipmap: false
        }

        // ── selection state ──────────────────────────────────────
        Item {
            id: sel
            anchors.fill: parent

            property bool pressed: false
            property bool dragging: false
            property real px: 0; property real py: 0      // press point
            property real cx: 0; property real cy: 0      // pointer
            property bool hasPointer: false

            function reset() { pressed = false; dragging = false; hasPointer = false }

            readonly property var hovered: {
                if (!hasPointer) return null;
                for (const r of root.windows)
                    if (cx >= r.x && cx < r.x + r.w && cy >= r.y && cy < r.y + r.h) return r;
                return null;
            }
            readonly property var dragRect: {
                const x1 = Math.round(Math.min(px, cx)), y1 = Math.round(Math.min(py, cy));
                const x2 = Math.round(Math.max(px, cx)), y2 = Math.round(Math.max(py, cy));
                return { x: x1, y: y1, w: x2 - x1, h: y2 - y1 };
            }
            readonly property var rect: dragging ? dragRect : hovered

            // dim everything but the selection
            readonly property color dim: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.45)
            readonly property real sx: rect ? rect.x : 0
            readonly property real sy: rect ? rect.y : height
            readonly property real sw: rect ? rect.w : 0
            readonly property real sh: rect ? rect.h : 0

            Rectangle { color: sel.dim; x: 0; y: 0; width: sel.width; height: sel.sy }
            Rectangle { color: sel.dim; x: 0; y: sel.sy + sel.sh; width: sel.width; height: Math.max(0, sel.height - sel.sy - sel.sh) }
            Rectangle { color: sel.dim; x: 0; y: sel.sy; width: sel.sx; height: sel.sh }
            Rectangle { color: sel.dim; x: sel.sx + sel.sw; y: sel.sy; width: Math.max(0, sel.width - sel.sx - sel.sw); height: sel.sh }

            Rectangle {
                visible: sel.rect !== null
                x: sel.sx - 1; y: sel.sy - 1
                width: sel.sw + 2; height: sel.sh + 2
                color: "transparent"
                border.width: 1
                border.color: Theme.accent
                opacity: sel.dragging ? 1 : 0.6
            }

            Rectangle {
                id: label
                visible: sel.rect !== null && sel.sw > 0 && sel.sh > 0
                width: size.implicitWidth + 12
                height: size.implicitHeight + 6
                radius: Theme.radius
                color: Theme.bg
                border.width: 1
                border.color: Theme.outline
                // below the selection, else above it, else inside its bottom edge
                x: Math.max(4, Math.min(sel.sx, sel.width - width - 4))
                y: sel.sy + sel.sh + 6 + height <= sel.height ? sel.sy + sel.sh + 6
                 : sel.sy - height - 6 >= 0 ? sel.sy - height - 6
                 : sel.sy + sel.sh - height - 6

                Text {
                    id: size
                    anchors.centerIn: parent
                    text: `${Math.round(sel.sw)}×${Math.round(sel.sh)}`
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.CrossCursor

                onPositionChanged: mouse => {
                    sel.cx = mouse.x; sel.cy = mouse.y; sel.hasPointer = true;
                    if (sel.pressed && !sel.dragging
                        && (Math.abs(sel.cx - sel.px) > 3 || Math.abs(sel.cy - sel.py) > 3))
                        sel.dragging = true;
                }
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) { root.finish(""); return; }
                    sel.px = sel.cx = mouse.x; sel.py = sel.cy = mouse.y;
                    sel.hasPointer = true;
                    sel.pressed = true;
                    sel.dragging = false;
                }
                onReleased: mouse => {
                    if (mouse.button !== Qt.LeftButton || !sel.pressed) return;
                    sel.pressed = false;
                    if (sel.dragging) {
                        const r = sel.dragRect;
                        sel.dragging = false;
                        if (r.w >= 1 && r.h >= 1) root.confirm(r);
                    } else if (sel.hovered) {
                        root.confirm(sel.hovered);
                    }
                }
            }
        }

        Item {
            id: keys
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    root.finish("");
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.confirm(sel.rect);
                } else {
                    return;
                }
                event.accepted = true;
            }
        }
    }
}
