import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.common

// Real htop for the "procs" card: a translucent alacritty window (class qs-htop) that
// Hyprland floats on the widgets workspace (window rule "qs-htop" in hyprland.lua, which
// also gives it Hyprland's blur = glass). Quickshell owns it:
//  - spawned once at startup (silently, on the widgets workspace) if the card is shown;
//    if the user closes it (q / SUPER+Q) it comes back the next time the widgets
//    workspace is shown, never in a loop
//  - kept exactly over the card's content area (Globals.htopRect, set by DashProcs.qml),
//    re-placed after every layout change once the card animation has settled
//  - parked off-screen while the layout editor is open (so it can't block dragging)
//  - closed when the card is hidden
// Only ever one: a spawn is skipped while one is mapped or in flight, and the spawn itself
// is guarded by pgrep (covers Quickshell reloads, before the toplevel list is populated).
Scope {
    id: dock

    required property bool shown      // widgets workspace is on screen
    required property bool editing    // layout editor open
    required property bool wanted     // procs card is part of the layout

    readonly property string appId: "qs-htop"
    readonly property string sel: "class:^qs-htop$"
    readonly property rect rect: Globals.htopRect

    readonly property var toplevel: ToplevelManager.toplevels.values.find(t => t.appId === dock.appId) ?? null
    readonly property bool mapped: toplevel !== null
    Binding { target: Globals; property: "htopMapped"; value: dock.mapped }

    property bool started: false      // startup delay passed (toplevel list populated)
    property bool spawning: false     // spawn in flight, until mapped or timeout
    property string placed: ""        // last geometry dispatched, skips repeats

    readonly property var command: [
        "sh", "-c",
        "pgrep -f '^alacritty --class qs-htop' >/dev/null || exec alacritty --class qs-htop"
        + " -o window.opacity=0.55 -o 'window.decorations=\"None\"'"
        + " -o font.size=8 -o 'window.padding={x=6,y=4}' -o scrolling.history=0"
        + " -e htop"
    ]

    function spawn() {
        if (!started || !wanted || mapped || spawning) return;
        spawning = true;
        spawnTimeout.restart();
        Quickshell.execDetached(command);
    }
    function close() {
        if (mapped) Hyprland.dispatch(`hl.dsp.window.close({ window = "${sel}" })`);
    }
    // move/resize the window to the card's content area (or off-screen while editing)
    function place(force) {
        if (!mapped) return;
        if (!wanted) { close(); return; }
        const r = rect;
        if (r.width < 40 || r.height < 40) return;     // card not laid out yet
        const x = Math.round(r.x), y = Math.round(r.y);
        const w = Math.round(r.width), h = Math.round(r.height);
        const g = editing ? `off ${w}x${h}` : `${x},${y} ${w}x${h}`;
        if (!force && g === placed) return;
        placed = g;
        // parked far left of every monitor while editing; stays on the widgets workspace
        const mv = `hl.dsp.window.move({ x = ${editing ? -20000 : x}, y = ${y}, window = "${sel}" })`;
        const rs = `hl.dsp.window.resize({ x = ${w}, y = ${h}, window = "${sel}" })`;
        // move, resize, move: resize keeps the window centre (so resize in place, then
        // move again to land exactly). One `hyprctl --batch` keeps the order:
        // separate Hyprland.dispatch() calls can arrive out of order, and then the
        // resize got lost.
        Quickshell.execDetached(["hyprctl", "--batch", [mv, rs, mv].map(c => "dispatch " + c).join(" ; ")]);
    }

    onMappedChanged: {
        placed = "";
        if (mapped) { spawning = false; spawnTimeout.stop(); place(true); }
    }
    onWantedChanged: { if (wanted) { spawn(); settle.restart(); } else close(); }
    onShownChanged: { if (shown) { spawn(); place(true); } }
    onEditingChanged: place(false)
    onRectChanged: settle.restart()

    // the card animates (170ms) on layout changes: place once it has settled
    Timer { id: settle; interval: 220; onTriggered: dock.place(false) }
    // a spawn that never mapped (e.g. alacritty failed): allow the next trigger to retry
    Timer { id: spawnTimeout; interval: 8000; onTriggered: dock.spawning = false }
    Timer {
        interval: 1500
        running: true
        onTriggered: {
            dock.started = true;
            if (dock.wanted) { dock.spawn(); dock.place(true); }
            else dock.close();
        }
    }
}
