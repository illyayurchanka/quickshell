import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common

// Widget space: a real toplevel window ("qs-widgets") that lives on its own workspace
// (Globals.widgetsWorkspace = 10). hyprland.lua places it there silently and lays the
// workspace out so it fills the screen; SUPER+0 focuses that workspace.
// The clock in the bar and `qs ipc call dashboard toggle|open|close` switch to it and back.
// Cards are laid out by DashGrid from widgets-layout.json; `qs ipc call dashboard edit`
// (or the pencil button bottom-right) toggles the layout editor.
Scope {
    id: root

    readonly property int ws: Globals.widgetsWorkspace
    // shown on any monitor
    readonly property bool shown: Hyprland.monitors.values.some(m => m.activeWorkspace?.id === ws)
    readonly property bool focused: Hyprland.focusedWorkspace?.id === ws
    // last normal workspace, to go back to
    property int previous: 1

    Binding { target: Globals; property: "dashboardOpen"; value: root.shown }

    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            const id = Hyprland.focusedWorkspace?.id ?? 0;
            if (id > 0 && id !== root.ws) root.previous = id;
        }
    }

    function focusWorkspace(id) {
        Hyprland.dispatch(`hl.dsp.focus({workspace=${id}})`);
    }
    // true while Hyprland knows a toplevel for our window
    readonly property bool mapped: Hyprland.toplevels.values.some(t => t.title === "qs-widgets")

    // Re-map the window after the compositor closed it (e.g. SUPER+Q on the widgets
    // workspace); the window rule puts the new one back on the widgets workspace.
    // `recreating` guards against our own hide/show re-triggering this (that looped
    // every 250ms: the window flickered, went urgent and yanked workspace focus).
    property bool recreating: false
    function recreate() { if (!recreating) reopen.restart() }
    Timer {
        id: reopen
        interval: 250
        onTriggered: {
            root.recreating = true;
            win.visible = false;
            Qt.callLater(() => { win.visible = true; root.recreating = false; });
        }
    }

    function open() {
        if (!win.visible || !mapped) recreate();
        focusWorkspace(ws);
    }
    function close() {
        if (focused) focusWorkspace(previous);
    }
    function toggle() {
        if (focused) close(); else open();
    }
    function edit() {
        if (grid.editMode) { grid.finish(); return; }
        open();
        grid.startEdit();
    }

    Connections {
        target: Globals
        function onDashboardRequest(action) {
            if (action === "open") root.open();
            else if (action === "close") root.close();
            else root.toggle();
        }
    }

    // real htop docked over the procs card (see HtopDock.qml)
    HtopDock {
        shown: root.shown
        editing: grid.editMode
        wanted: grid.ready && (grid.items.find(i => i.id === "procs")?.visible ?? false)
    }

    IpcHandler {
        target: "dashboard"
        function toggle(): void { root.toggle() }
        function open(): void { root.open() }
        function close(): void { root.close() }
        function edit(): void { root.edit() }
    }

    FloatingWindow {
        id: win
        title: "qs-widgets"
        visible: true
        implicitWidth: 1440
        implicitHeight: 960
        color: Theme.bg

        // closed by the compositor (e.g. SUPER+Q): map a fresh one; the window rule puts it
        // back on the widgets workspace
        onClosed: root.recreate()

        // wallpaper look, slightly dimmed so the cards read well
        Image {
            anchors.fill: parent
            source: Theme.wallpaper
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(win.width, win.height)
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.bg, 0.55)
        }

        // ---------------- grid of cards (+ layout editor) ----------------
        // lines up with the bar pill: 8px side margins, starts just below it
        DashGrid {
            id: grid
            anchors { fill: parent; topMargin: Theme.barHeight + 6 }
        }
    }
}
