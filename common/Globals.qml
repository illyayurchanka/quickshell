pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property bool launcherOpen: false
    property bool settingsOpen: false
    // ask every BarPill to "open" (gear expand), "close" or "toggle"
    // (`qs ipc call bar ...`, bound to 4-finger swipes in hyprland.lua)
    signal barRequest(string action)

    // left-side panel (SidePanel.qml): counters, the notifications / mail / agents / todo
    // views and the calendar; toggled with `qs ipc call sidepanel ...` (SUPER+A in
    // hyprland.lua) or the bar's clock. Services that feed it (Notifs, GmailFeed,
    // AgentsFeed, LogseqTodo, the clock) only poll / animate while it is open.
    property bool sidebarOpen: false

    // Quickshell 0.3.2 parses Hyprland 0.57's j/workspaces with id = -1 for every workspace
    // except the focused one (only the name survives), so recover numeric ids from the name.
    function wsId(w) {
        if (!w) return -1;
        if (w.id > 0) return w.id;
        const n = parseInt(w.name, 10);
        return String(n) === String(w.name) ? n : -1;
    }
}
